import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/doc.dart';

import '../../domain/bridge/bridge_rules.dart';
import '../../domain/stock/stock_rules.dart';

abstract interface class StockRepository {
  /// All of them, by description.
  Stream<DocList<TechStockItem>> watchItems();

  /// Movements of an item, the newest first.
  Stream<DocList<TechStockMovement>> watchMovements(String itemId);

  String newMovementId();

  /// The movement, the totals of its item and what castros-finance has to know, all together.
  void add(StockWrite write, {List<BridgeWrite> events});

  /// Limit and archive: never the totals.
  void update(Doc<TechStockItem> before, TechStockItem after);

  /// Takes back the lot [lot]. On the server, because the average is added up again from every
  /// movement and castros-finance may already know about the purchase. Offline it throws
  /// `RefusedException(needsConnection)`.
  Future<void> annulLot(
    Doc<TechStockMovement> lot, {
    required TechStockMovement Function(TechStockItem item) movement,
    required List<BridgeWrite> Function(BridgeEvent? event) events,
  });

  /// Adds up the totals of the item again from its movements. The same about the server.
  Future<void> recalculate(String itemId);
}
