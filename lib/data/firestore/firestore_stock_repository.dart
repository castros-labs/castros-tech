import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/store.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../../application/stock/stock_repository.dart';
import '../../domain/bridge/bridge_rules.dart';
import '../../domain/refusal.dart';
import '../../domain/stock/stock_rules.dart';
import 'bridge_producer.dart';
import 'firestore_work_order_repository.dart';
import 'stock_writer.dart';
import 'tech_store.dart';

/// `tech/main/stockItems` and `stockMovements`.
class FirestoreStockRepository implements StockRepository {
  const FirestoreStockRepository(this._store);

  final TechStore _store;

  StockWriter get _writer => StockWriter(_store);
  BridgeProducer get _bridge => BridgeProducer(_store);

  @override
  Stream<DocList<TechStockItem>> watchItems() => _store.watchCached(
    _writer.items,
    TechStockItem.fromJson,
    (a, b) => _sortKey(a.value).compareTo(_sortKey(b.value)),
  );

  static String _sortKey(TechStockItem item) => normalizeText('${item.description} ${item.model ?? ''}');

  Query<Map<String, dynamic>> _movementsOf(String itemId) => _writer.movements.where('itemId', isEqualTo: itemId);

  @override
  Stream<DocList<TechStockMovement>> watchMovements(String itemId) =>
      _store.watch(_movementsOf(itemId), TechStockMovement.fromJson, (a, b) => StockRules.inOrder(b, a));

  @override
  String newMovementId() => _writer.movements.doc().id;

  @override
  void add(StockWrite write, {List<BridgeWrite> events = const []}) => _store.commit(
    (batch) {
      _writer.addToBatch(batch, write);
      for (final event in events) {
        _bridge.addToBatch(batch, event);
      }
    },
    refusedAs: FirestoreWorkOrderRepository.stockRefused,
    wasApplied: () => _writer.wasApplied(write),
  );

  @override
  void update(Doc<TechStockItem> before, TechStockItem after) => _store.commitChanges(
    _writer.items.doc(before.id),
    before.value.toJson(),
    TechStockItem.fromJson(after.toJson()).toJson(),
  );

  @override
  Future<void> annulLot(
    Doc<TechStockMovement> lot, {
    required TechStockMovement Function(TechStockItem item) movement,
    required List<BridgeWrite> Function(BridgeEvent? event) events,
  }) => _recalculated(lot.value.itemId, (known) => known.where((movement) => movement.id != lot.id), (
    transaction,
    item,
    after,
  ) async {
    // Its own id: annulled twice, it only counts once.
    final id = '${lot.id}-1';
    final done = await transaction.get(_writer.movements.doc(id));
    if (done.exists) return;
    final isTold = BridgeRules.isLotTold(lot.value);
    final eventId = BridgeRules.lotEventId(lot.id);
    final event = isTold ? _bridge.read(await transaction.get(_bridge.document(eventId))) : null;
    if (isTold && event == null) throw const RefusedException(Refusal.stockChanged);
    _writer.addToTransaction(transaction, id, movement(item), after);
    for (final write in events(event)) {
      if (write.kind == BridgeWriteKind.same) {
        _bridge.updateInTransaction(transaction, write);
      } else {
        _bridge.addToTransaction(transaction, write);
        transaction.set(
          _store.newAuditEntry,
          _store.auditEntry(
            _bridge.document(write.event.eventId),
            'Estorno de um movimento que a Finance já tratou',
            action: 'bridgeReversal',
          ),
        );
      }
    }
  });

  @override
  Future<void> recalculate(String itemId) => _recalculated(
    itemId,
    (known) => known,
    (transaction, item, after) async => transaction.update(_writer.items.doc(itemId), StockWriter.totals(after)),
  );

  /// The movements come from the server; one that another phone sends in between moves the item, and
  /// the transaction starts again.
  Future<void> _recalculated(
    String itemId,
    Iterable<Doc<TechStockMovement>> Function(Iterable<Doc<TechStockMovement>> known) counted,
    Future<void> Function(Transaction transaction, TechStockItem item, TechStockItem after) write,
  ) async {
    try {
      await _store.onServer((transaction) async {
        final item = _store.read(await transaction.get(_writer.items.doc(itemId)), TechStockItem.fromJson)?.value;
        if (item == null) throw const RefusedException(Refusal.stockChanged);
        final found = await _store.fromServer(_movementsOf(itemId));
        final movements = [for (final doc in found.docs) ?_store.read(doc, TechStockMovement.fromJson)];
        // One that this version cannot read would be left out of the totals.
        if (movements.length != found.docs.length) throw const RefusedException(Refusal.stockChanged);
        await write(transaction, item, StockRules.recalculated(item, counted(movements)));
      });
    } on NeedsConnection {
      throw const RefusedException(Refusal.needsConnection);
    }
  }
}
