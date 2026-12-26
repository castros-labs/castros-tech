import 'dart:math';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/store.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../../application/price_book/price_book_repository.dart';
import '../../application/workorders/work_order_repository.dart';
import '../../domain/bridge/bridge_rules.dart';
import '../../domain/payments/payment_rules.dart';
import '../../domain/refusal.dart';
import '../../domain/workorders/quote_rules.dart';
import 'bridge_producer.dart';
import 'firestore_price_book_repository.dart';
import 'tech_store.dart';

/// `tech/main/workOrders` and their counter.
class FirestoreWorkOrderRepository implements WorkOrderRepository {
  const FirestoreWorkOrderRepository(this._store);

  /// Told to the owner instead of the code when the rules refuse a payment.
  static const paymentRefused = 'payment-confirmed-meanwhile';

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
  };

  final TechStore _store;

  BridgeProducer get _bridge => BridgeProducer(_store);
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
    List<PriceBookWrite> book = const [],
  }) {
    final json = _checked(after);
    final fields = TechStore.withTimestamps({
      ...changes(before.value.toJson(), json),
      if (after.quote != before.value.quote)
        for (final field in _quoteFields) field: json[field] ?? FieldValue.delete(),
    });
    final partFields = [
      for (final (:id, :before, :after) in parts)
        (
          id: id,
          isNew: before == null,
          fields: TechStore.withTimestamps(
            changes(before?.toJson() ?? const {}, TechPart.fromJson(after.toJson()).toJson()),
          ),
        ),
    ];
    if (history case (:final add, :final remove)) {
      if (add != null && after.statusHistory.length > before.value.statusHistory.length) {
        fields['statusHistory'] = FieldValue.arrayUnion([TechStore.withTimestamps(add.toJson())]);
      } else if (remove != null) {
        fields['statusHistory'] = FieldValue.arrayRemove([TechStore.withTimestamps(remove.toJson())]);
      }
      // Otherwise it was full: the oldest entry left, and the list goes whole.
    }
    if (fields.isEmpty && parts.isEmpty && book.isEmpty) return;
    _store.commit((batch) {
      batch.update(_orders.doc(before.id), {...fields, 'updatedAt': FieldValue.serverTimestamp()});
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
    }, refusedAs: paymentRefused);
  }

  @override
  Future<void> reversePayment(
    String orderId,
    String id, {
    required TechPayment before,
    required TechPayment after,
    required List<BridgeWrite> events,
  }) => _transaction((transaction) async {
    final document = _orders.doc(orderId);
    final order = _store.read(await transaction.get(document), TechWorkOrder.fromJson)?.value;
    // The answer to the last attempt was lost.
    if (order?.payments?[id] == after) return;
    if (order == null || order.payments?[id] != before) throw const RefusedException(Refusal.workOrderChanged);
    transaction.update(document, _paymentFields(id, PaymentRules.withPayment(order, id, after)));
    for (final event in events) {
      _bridge.addToTransaction(transaction, event);
      if (event.kind == BridgeWriteKind.reversal) {
        transaction.set(
          _store.newAuditEntry,
          _store.auditEntry(
            _bridge.document(event.event.eventId),
            'Estorno de um movimento já confirmado',
            action: 'bridgeReversal',
          ),
        );
      }
    }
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
        return await _transaction((transaction) => _assign(transaction, id));
      } on FirebaseException catch (error) {
        if (error.code != 'permission-denied' || attempt == _maxAttempts) rethrow;
        await Future<void>.delayed(Duration(milliseconds: 100 * attempt + _random.nextInt(200)));
      }
    }
  }

  Future<void> _assign(Transaction transaction, String id) async {
    final order = await transaction.get(_orders.doc(id));
    // Another device was faster, or the answer to the last attempt was lost.
    if (!order.exists || order.data()!['woNumber'] != null) return;
    final counter = await transaction.get(_counter);
    final payments = _store.read(order, TechWorkOrder.fromJson)?.value.payments ?? const {};
    final events = [
      for (final payment in payments.values) _bridge.read(await transaction.get(_bridge.document(payment.eventId))),
    ];
    final number = counter.exists ? counter.data()!['next'] as int : 1;
    final woNumber = 'WO-${'$number'.padLeft(4, '0')}';
    _moveCounter(transaction, counter, number + 1);
    // Those that Finance did not see yet show the final number.
    for (final (index, payment) in payments.values.indexed) {
      if (events[index]?.status != BridgeEventStatus.pending) continue;
      transaction.update(_bridge.document(payment.eventId), {
        'description': BridgeRules.describe(woNumber, payment),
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
  Future<void> setFirstNumber(int number) => _transaction((transaction) async {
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
  Future<void> delete(String id) async {
    final found = await _store.fromServer(_orders.where(FieldPath.documentId, isEqualTo: id));
    if (found.docs.isEmpty) return;
    if (found.docs.single.data()['status'] != TechWorkOrderStatus.received.wire) {
      throw const RefusedException(Refusal.workOrderInProgress);
    }
    final payments = _store.read(found.docs.single, TechWorkOrder.fromJson)?.value.payments ?? const {};
    if (payments.values.any((payment) => payment.annulledAt == null)) {
      throw const RefusedException(Refusal.hasPayments);
    }
    // Left from an approval that was taken back.
    final parts = await _store.fromServer(_parts(id));
    _store.commit((batch) {
      _store.deleteForGood(batch, [for (final part in parts.docs) part.reference, _orders.doc(id)]);
      _store.audit(batch, _orders.doc(id), 'WO em Receção apagada');
    });
  }

  /// Transactions only exist on the server.
  Future<T> _transaction<T>(Future<T> Function(Transaction transaction) run) async {
    try {
      return await _store.db.runTransaction(run, timeout: DomainStore.serverTimeout);
    } on FirebaseException catch (error) {
      if (const {'unavailable', 'deadline-exceeded'}.contains(error.code)) {
        throw const RefusedException(Refusal.needsConnection);
      }
      rethrow;
    }
  }

  static Map<String, Object?> _checked(TechWorkOrder order) => TechWorkOrder.fromJson(order.toJson()).toJson();
}
