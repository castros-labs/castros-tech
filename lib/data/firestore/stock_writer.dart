import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/store.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/stock/stock_rules.dart';
import 'tech_store.dart';

/// `tech/main/stockMovements` and the totals they move in `stockItems` (RF-TECH-21). Shared by the
/// stock and by the work orders that take parts from it.
class StockWriter {
  const StockWriter(this._store);

  final TechStore _store;

  CollectionReference<Map<String, dynamic>> get items => _store.collection('stockItems');
  CollectionReference<Map<String, dynamic>> get movements => _store.collection('stockMovements');

  /// The quantity moves by increments, so that two phones without a connection add up. The rules only
  /// create movements: a batch sent twice, or the same change made on two phones, is refused whole.
  void addToBatch(WriteBatch batch, StockWrite write) {
    final (:id, :movement, :before, :after) = write;
    final expensed = movement.quantity.sign * (movement.expensedUnits ?? 0);
    final json = TechStockItem.fromJson(after.toJson()).toJson();
    final known = before?.toJson() ?? const {};
    batch
      ..set(movements.doc(id), _new(movement))
      ..set(items.doc(movement.itemId), {
        if (before == null) ...{
          for (final MapEntry(:key, :value) in json.entries) key: ?value,
          'createdAt': FieldValue.serverTimestamp(),
        },
        for (final field in const ['expensedWoIds', 'archived'])
          if (json[field] != known[field] && before != null) field: json[field] ?? FieldValue.delete(),
        'quantityOnHand': FieldValue.increment(movement.quantity),
        'expensedQuantity': FieldValue.increment(expensed),
        'avgUnitCostCents': after.avgUnitCostCents.cents,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
  }

  static Map<String, Object?> _new(TechStockMovement movement) =>
      forCreate(TechStore.withTimestamps(TechStockMovement.fromJson(movement.toJson()).toJson()));

  void addToTransaction(Transaction transaction, String id, TechStockMovement movement, TechStockItem after) =>
      transaction
        ..set(movements.doc(id), _new(movement))
        ..update(items.doc(movement.itemId), totals(after));

  /// All of them at once, for what was added up again.
  static Map<String, Object?> totals(TechStockItem item) => {
    'quantityOnHand': item.quantityOnHand,
    'avgUnitCostCents': item.avgUnitCostCents.cents,
    'expensedQuantity': item.expensedQuantity,
    'expensedWoIds': item.expensedWoIds ?? FieldValue.delete(),
    'updatedAt': FieldValue.serverTimestamp(),
  };

  /// The server already has this very movement, and not the one that another phone made with the same id.
  Future<bool> wasApplied(StockWrite write) async {
    try {
      final snapshot = await movements
          .doc(write.id)
          .get(const GetOptions(source: Source.server))
          .timeout(DomainStore.serverTimeout);
      return _store.read(snapshot, TechStockMovement.fromJson)?.value == write.movement;
    } on Object {
      return false;
    }
  }
}
