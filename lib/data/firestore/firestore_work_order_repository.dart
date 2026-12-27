import 'dart:math';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/store.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../../application/price_book/price_book_repository.dart';
import '../../application/workorders/work_order_repository.dart';
import '../../domain/bridge/bridge_rules.dart';
import '../../domain/parts/part_rules.dart';
import '../../domain/payments/payment_rules.dart';
import '../../domain/refusal.dart';
import '../../domain/stock/stock_rules.dart';
import 'bridge_producer.dart';
import 'firestore_price_book_repository.dart';
import 'stock_writer.dart';
import 'tech_store.dart';

/// `tech/main/workOrders` and their counter.
class FirestoreWorkOrderRepository implements WorkOrderRepository {
  const FirestoreWorkOrderRepository(this._store);

  /// Told to the owner instead of the code when the rules refuse a payment or a purchase.
  static const eventRefused = 'event-confirmed-meanwhile';

  /// The same for a change that moves the stock.
  static const stockRefused = 'stock-changed-meanwhile';

  static const _purchaseFields = [
    'supplierId',
    'supplierName',
    'orderedOn',
    'orderRef',
    'trackingNumber',
    'expectedOn',
    'warranty',
    'unitCostCents',
    'shippingCents',
    'fundingKey',
    'bridgeEventId',
  ];
  static const _maxAttempts = 5;
  static final _random = Random();

  /// What comes from a quote.
  static const _quoteFields = {
    'quote',
    'quoteInternal',
    'previousQuote',
    'finalPriceCents',
    'laborCents',
    'shippingClientCents',
    'partsClientCents',
    'partsCostCents',
    'shippingCostCents',
    'warrantyCost',
  };

  final TechStore _store;

  BridgeProducer get _bridge => BridgeProducer(_store);
  StockWriter get _stock => StockWriter(_store);
  CollectionReference<Map<String, dynamic>> get _orders => _store.collection('workOrders');
  CollectionReference<Map<String, dynamic>> get _clients => _store.collection('clients');
  CollectionReference<Map<String, dynamic>> get _devices => _store.collection('devices');
  DocumentReference<Map<String, dynamic>> get _counter => _store.collection('counters').doc('workOrders');

  @override
  Stream<DocList<TechWorkOrder>> watchWorkOrders() => _store.watchCached(
    _orders,
    TechWorkOrder.fromJson,
    (a, b) => b.value.lastStatusChangeAt.compareTo(a.value.lastStatusChangeAt),
  );

  CollectionReference<Map<String, dynamic>> _parts(String orderId) => _orders.doc(orderId).collection('parts');

  @override
  Stream<DocList<TechPart>> watchParts(String orderId) => _store.watch(
    _parts(orderId),
    TechPart.fromJson,
    (a, b) => normalizeText(a.value.description).compareTo(normalizeText(b.value.description)),
  );

  @override
  String newPartId() => _orders.doc().id;

  @override
  ({String clientId, String deviceId, String orderId}) newIds() =>
      (clientId: _clients.doc().id, deviceId: _devices.doc().id, orderId: _orders.doc().id);

  @override
  void create(IntakeWrites writes) {
    // Checked before anything is written.
    final client = writes.newClient?.client;
    final device = writes.newDevice?.device;
    final clientJson = client == null ? null : TechClient.fromJson(client.toJson()).toJson();
    final deviceJson = device == null ? null : TechDevice.fromJson(device.toJson()).toJson();
    final orderJson = _checked(writes.order.order);
    final deviceChanges = switch (writes.changedDevice) {
      (:final before, :final after) => changes(before.value.toJson(), TechDevice.fromJson(after.toJson()).toJson()),
      null => const <String, Object?>{},
    };
    _store.commit((batch) {
      if (clientJson != null) {
        batch.set(_clients.doc(writes.newClient!.id), forCreate(TechStore.withTimestamps(clientJson)));
      }
      if (deviceJson != null) {
        batch.set(_devices.doc(writes.newDevice!.id), forCreate(TechStore.withTimestamps(deviceJson)));
      }
      if (deviceChanges.isNotEmpty) {
        batch.update(_devices.doc(writes.changedDevice!.before.id), {
          ...TechStore.withTimestamps(deviceChanges),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
      batch.set(_orders.doc(writes.order.id), forCreate(TechStore.withTimestamps(orderJson)));
    });
  }

  @override
  void update(
    Doc<TechWorkOrder> before,
    TechWorkOrder after, {
    HistoryEdit? history,
    List<PartEdit> parts = const [],
    List<StockWrite> stock = const [],
    List<PriceBookWrite> book = const [],
    List<BridgeWrite> events = const [],
  }) {
    final json = _checked(after);
    final fields = TechStore.withTimestamps({
      ...changes(before.value.toJson(), json)
        ..remove('openOrders')
        ..remove('returnShipments'),
      ..._openOrderFields(before.value, after),
      ..._shipmentFields(before.value, after),
      if (after.quote != before.value.quote)
        for (final field in _quoteFields) field: json[field] ?? FieldValue.delete(),
    });
    final partFields = [for (final part in parts) (id: part.id, isNew: part.before == null, fields: _partFields(part))];
    if (history case (:final add, :final remove)) {
      if (add != null && after.statusHistory.length > before.value.statusHistory.length) {
        fields['statusHistory'] = FieldValue.arrayUnion([TechStore.withTimestamps(add.toJson())]);
      } else if (remove != null) {
        fields['statusHistory'] = FieldValue.arrayRemove([TechStore.withTimestamps(remove.toJson())]);
      }
      // Otherwise it was full: the oldest entry left, and the list goes whole.
    }
    if (fields.isEmpty && parts.isEmpty && stock.isEmpty && book.isEmpty && events.isEmpty) return;
    _store.commit(
      (batch) {
        batch.update(_orders.doc(before.id), {...fields, 'updatedAt': FieldValue.serverTimestamp()});
        for (final write in stock) {
          _stock.addToBatch(batch, write);
        }
        for (final (:id, :isNew, :fields) in partFields) {
          final document = _parts(before.id).doc(id);
          if (isNew) {
            batch.set(document, forCreate(fields));
          } else {
            batch.update(document, {...fields, 'updatedAt': FieldValue.serverTimestamp()});
          }
        }
        for (final entry in book) {
          FirestorePriceBookRepository.addToBatch(_store, batch, entry);
        }
        for (final event in events) {
          _bridge.addToBatch(batch, event);
        }
      },
      refusedAs: stock.isNotEmpty
          ? stockRefused
          : events.isEmpty
          ? null
          : eventRefused,
      wasApplied: stock.isEmpty ? null : () => _stock.wasApplied(stock.first),
    );
  }

  /// One by one: another device may have sent others.
  static Map<String, Object?> _shipmentFields(TechWorkOrder before, TechWorkOrder after) {
    final (old, now) = (before.returnShipments ?? const {}, after.returnShipments ?? const {});
    return {
      for (final number in {...old.keys, ...now.keys})
        if (old[number] != now[number]) 'returnShipments.$number': now[number]?.toJson() ?? FieldValue.delete(),
    };
  }

  /// One by one: another device may have ordered or received others.
  static Map<String, Object?> _openOrderFields(TechWorkOrder before, TechWorkOrder after) {
    final (old, now) = (before.openOrders ?? const {}, after.openOrders ?? const {});
    return {
      for (final id in {...old.keys, ...now.keys})
        if (old[id] != now[id]) 'openOrders.$id': now[id]?.toJson() ?? FieldValue.delete(),
    };
  }

  /// A purchase goes whole. With only what changed, two phones that bought the same part would leave
  /// the cost of one with the supplier of the other.
  static Map<String, Object?> _partFields(PartEdit part) {
    final before = part.before?.toJson() ?? const {};
    final after = TechPart.fromJson(part.after.toJson()).toJson();
    final fields = changes(before, after);
    final isPurchase = before['orderedOn'] != null || after['orderedOn'] != null;
    return TechStore.withTimestamps({
      ...fields,
      if (isPurchase && _purchaseFields.any(fields.containsKey))
        for (final field in _purchaseFields) field: after[field] ?? FieldValue.delete(),
    });
  }

  @override
  Stream<DocList<BridgeEvent>> watchEvents(String orderId) => _bridge.watch(orderId);

  @override
  void savePayment(Doc<TechWorkOrder> before, String id, TechWorkOrder after, List<BridgeWrite> events) {
    final fields = _paymentFields(id, after);
    _store.commit((batch) {
      batch.update(_orders.doc(before.id), fields);
      for (final event in events) {
        _bridge.addToBatch(batch, event);
      }
    }, refusedAs: eventRefused);
  }

  @override
  Future<void> reversePayment(
    String orderId,
    String id, {
    required TechPayment before,
    required TechPayment after,
    required List<BridgeWrite> events,
  }) => _store.changeOnServer((transaction) async {
    final document = _orders.doc(orderId);
    final order = _store.read(await transaction.get(document), TechWorkOrder.fromJson)?.value;
    // The answer to the last attempt was lost.
    if (order?.payments?[id] == after) return;
    if (order == null || order.payments?[id] != before) throw const RefusedException(Refusal.workOrderChanged);
    transaction.update(document, _paymentFields(id, PaymentRules.withPayment(order, id, after)));
    _bridge.reverse(transaction, events);
  });

  @override
  Future<void> reversePurchase(Doc<TechWorkOrder> order, WorkOrderOutcome outcome, List<BridgeWrite> events) =>
      _store.changeOnServer((transaction) async {
        final edit = outcome.parts.single;
        final document = _parts(order.id).doc(edit.id);
        final part = _store.read(await transaction.get(document), TechPart.fromJson)?.value;
        // The answer to the last attempt was lost.
        if (part == edit.after) return;
        if (part == null || part != edit.before) throw const RefusedException(Refusal.workOrderChanged);
        transaction
          ..update(document, {..._partFields(edit), 'updatedAt': FieldValue.serverTimestamp()})
          ..update(_orders.doc(order.id), {
            ..._openOrderFields(order.value, outcome.order),
            'partsCostCents': outcome.order.partsCostCents.cents,
            'shippingCostCents': outcome.order.shippingCostCents.cents,
            'warrantyCost': outcome.order.warrantyCost?.toJson() ?? FieldValue.delete(),
            // Of a cancelled one: a part whose order never was has nothing to decide.
            'closure': ?outcome.order.closure?.toJson(),
            'updatedAt': FieldValue.serverTimestamp(),
          });
        _bridge.reverse(transaction, events);
      });

  @override
  Future<void> reverseShipment(
    Doc<TechWorkOrder> order,
    String number,
    WorkOrderOutcome outcome,
    List<BridgeWrite> events, {
    required TechReturnShipment before,
  }) => _store.changeOnServer((transaction) async {
    final document = _orders.doc(order.id);
    final current = _store.read(await transaction.get(document), TechWorkOrder.fromJson)?.value;
    final after = outcome.order.returnShipments?[number];
    if (current != null && current.returnShipments?[number] == after) return;
    if (current == null || current.returnShipments?[number] != before) {
      throw const RefusedException(Refusal.workOrderChanged);
    }
    transaction.update(document, {
      ..._shipmentFields(order.value, outcome.order),
      if (after == null) ...{
        ..._openOrderFields(order.value, outcome.order),
        'closure': ?outcome.order.closure?.toJson(),
      },
      'updatedAt': FieldValue.serverTimestamp(),
    });
    for (final part in outcome.parts) {
      transaction.update(_parts(order.id).doc(part.id), {
        ..._partFields(part),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
    _bridge.reverse(transaction, events);
  });

  static Map<String, Object?> _paymentFields(String id, TechWorkOrder after) {
    final json = _checked(after);
    return {
      'payments.$id': TechStore.withTimestamps(
        (json['payments']! as Map<String, Object?>)[id]! as Map<String, Object?>,
      ),
      'payment': json['payment'],
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }

  /// When another device moved the counter meanwhile, the rules refuse this one before Firestore says
  /// that it read an old counter, so the SDK does not try again: this does.
  @override
  Future<void> assignNumber(String id) async {
    for (var attempt = 1; ; attempt++) {
      try {
        // Transactions cannot search, so the parts are looked up before.
        final parts = await _store.fromServer(_parts(id));
        final claims = await _store.fromServer(_store.collection('claims').where('woId', isEqualTo: id));
        return await _store.onServer(
          (transaction) => _assign(transaction, id, [
            for (final part in parts.docs)
              if (part.data()['bridgeEventId'] case final String event) event,
            for (final claim in claims.docs)
              if (_store.read(claim, TechClaim.fromJson)?.value case final claim?)
                ...BridgeRules.toldClaimEvents(claim),
          ]),
        );
      } on FirebaseException catch (error) {
        if (error.code != 'permission-denied' || attempt == _maxAttempts) rethrow;
        await Future<void>.delayed(Duration(milliseconds: 100 * attempt + _random.nextInt(200)));
      }
    }
  }

  /// [purchases] are the bridge events of its parts and of their claims.
  Future<void> _assign(Transaction transaction, String id, List<String> purchases) async {
    final order = await transaction.get(_orders.doc(id));
    // Another device was faster, or the answer to the last attempt was lost.
    if (!order.exists || order.data()!['woNumber'] != null) return;
    final counter = await transaction.get(_counter);
    final value = _store.read(order, TechWorkOrder.fromJson)?.value;
    final payments = value?.payments ?? const {};
    final shipments = (value?.returnShipments ?? const {}).values.expand(BridgeRules.toldEvents);
    final events = [
      for (final eventId in [...payments.values.map((payment) => payment.eventId), ...shipments, ...purchases])
        ?_bridge.read(await transaction.get(_bridge.document(eventId))),
    ];
    final number = counter.exists ? counter.data()!['next'] as int : 1;
    final woNumber = 'WO-${'$number'.padLeft(4, '0')}';
    _moveCounter(transaction, counter, number + 1);
    // Those that Finance did not see yet show the final number.
    for (final event in events) {
      if (event.status != BridgeEventStatus.pending) continue;
      transaction.update(_bridge.document(event.eventId), {
        'description': BridgeRules.renumbered(event, woNumber),
        'reference.woNumber': woNumber,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
    transaction.update(_orders.doc(id), {
      'woNumber': woNumber,
      'numberStatus': TechNumberStatus.definitive.wire,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Future<int?> nextNumber() async {
    final found = await _store.fromServer(_counter.parent.where(FieldPath.documentId, isEqualTo: _counter.id));
    return found.docs.isEmpty ? null : TechCounter.fromJson(toContractJson(found.docs.single.data())).next;
  }

  @override
  Future<void> setFirstNumber(int number) => _store.changeOnServer((transaction) async {
    final counter = await transaction.get(_counter);
    if (counter.exists) throw const RefusedException(Refusal.numberingStarted);
    _moveCounter(transaction, counter, number);
  });

  void _moveCounter(Transaction transaction, DocumentSnapshot<Map<String, dynamic>> counter, int next) {
    if (counter.exists) {
      transaction.update(_counter, {'next': next, 'updatedAt': FieldValue.serverTimestamp()});
    } else {
      transaction.set(_counter, forCreate(TechCounter(next: next, schemaVersion: 1).toJson()));
    }
  }

  @override
  Future<List<DeletedFile>> delete(String id) async {
    final found = await _store.fromServer(_orders.where(FieldPath.documentId, isEqualTo: id));
    if (found.docs.isEmpty) return const [];
    if (found.docs.single.data()['status'] != TechWorkOrderStatus.received.wire) {
      throw const RefusedException(Refusal.workOrderInProgress);
    }
    final payments = _store.read(found.docs.single, TechWorkOrder.fromJson)?.value.payments ?? const {};
    if (payments.values.any((payment) => payment.annulledAt == null)) {
      throw const RefusedException(Refusal.hasPayments);
    }
    // Left from an approval that was taken back.
    final parts = await _store.fromServer(_parts(id));
    if (parts.docs.any((part) => part.data()['orderedOn'] != null)) {
      throw const RefusedException(Refusal.hasPurchases);
    }
    if (parts.docs.any(
      (part) => part.data()['source'] == TechPartSource.stock.wire && part.data()['deletedAt'] == null,
    )) {
      throw const RefusedException(Refusal.hasStockParts);
    }
    final photos = await _store.fromServer(_orders.doc(id).collection('photos'));
    final documents = await _store.fromServer(_orders.doc(id).collection('documents'));
    _store.commit((batch) {
      _store.deleteForGood(batch, [
        for (final doc in [...parts.docs, ...photos.docs, ...documents.docs]) doc.reference,
        _orders.doc(id),
      ]);
      _store.audit(batch, _orders.doc(id), 'WO em Receção apagada');
    }, wasApplied: () => _store.isGone(_orders.doc(id)));
    return [
      for (final doc in photos.docs)
        (id: doc.id, isPhoto: true, file: _store.read(doc, TechPhoto.fromJson)?.value.file),
      for (final doc in documents.docs)
        (id: doc.id, isPhoto: false, file: _store.read(doc, TechDocument.fromJson)?.value.file),
    ];
  }

  static Map<String, Object?> _checked(TechWorkOrder order) => TechWorkOrder.fromJson(order.toJson()).toJson();
}
