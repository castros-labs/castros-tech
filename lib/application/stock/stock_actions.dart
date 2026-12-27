import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/doc.dart';

import '../../domain/bridge/bridge_rules.dart';
import '../../domain/refusal.dart';
import '../../domain/stock/stock_rules.dart';
import 'stock_repository.dart';

/// A lot as the owner typed it. [fundingKey] null: already paid, castros-finance is not told.
typedef LotDraft = ({
  StockPart part,
  int quantity,
  Money total,
  LisbonDate boughtOn,
  String? supplierId,
  String? supplierName,
  String? fundingKey,
});

/// Use cases of the stock (RF-TECH-20, 22). A refused change throws [RefusedException].
final class StockActions {
  const StockActions(this._repository, this._now, this._today);

  final StockRepository _repository;
  final DateTime Function() _now;
  final LisbonDate Function() _today;

  /// Returns the ids of the item and of the movement that brought the lot in.
  ({String itemId, String movementId}) buy(DocList<TechStockItem>? items, LotDraft draft) {
    final stock = _stock(items);
    final id = _repository.newMovementId();
    stock.buy(
      id,
      draft.part,
      quantity: draft.quantity,
      total: draft.total,
      boughtOn: draft.boughtOn,
      supplierId: draft.supplierId,
      supplierName: draft.supplierName,
      fundingKey: draft.fundingKey,
    );
    final write = stock.writes.single;
    _repository.add(write, events: BridgeRules.lot(id, write.movement));
    return (itemId: write.movement.itemId, movementId: id);
  }

  /// [counted] is what is there now. Nothing happens when it is what the stock says.
  void adjust(DocList<TechStockItem>? items, String itemId, int counted, {required String reason}) {
    final stock = _stock(items);
    final item = stock[itemId];
    if (item == null) throw const RefusedException(Refusal.stockChanged);
    if (counted == item.quantityOnHand) return;
    stock.adjust(_repository.newMovementId(), itemId, counted - item.quantityOnHand, reason: reason);
    _repository.add(stock.writes.single);
  }

  void setThreshold(Doc<TechStockItem> item, int? threshold) =>
      _repository.update(item, item.value.copyWith(lowStockThreshold: threshold));

  void setArchived(Doc<TechStockItem> item, {required bool isArchived}) =>
      _repository.update(item, item.value.copyWith(archived: isArchived ? true : null));

  Future<void> annulLot(Doc<TechStockMovement> lot) => _repository.annulLot(
    lot,
    movement: (item) => TechStockMovement(
      itemId: lot.value.itemId,
      kind: TechStockMovementKind.stockOut,
      quantity: -lot.value.quantity,
      unitCostCents: lot.value.unitCostCents,
      undoes: lot.id,
      movedOn: _today(),
      at: _now(),
      schemaVersion: 1,
    ),
    events: (event) => event == null ? const [] : BridgeRules.lot(lot.id, lot.value, current: event),
  );

  Future<void> recalculate(String itemId) => _repository.recalculate(itemId);

  Stock _stock(DocList<TechStockItem>? items) => Stock(items?.docs, at: _now(), on: _today());
}
