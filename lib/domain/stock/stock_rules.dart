import 'dart:math';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/doc.dart';

import '../price_book/price_book_rules.dart';
import '../refusal.dart';

/// A movement to create and what it leaves in its item.
typedef StockWrite = ({String id, TechStockMovement movement, TechStockItem? before, TechStockItem after});

/// What identifies a part at home. An empty model serves several.
typedef StockPart = ({DeviceCategory category, String model, TechPartType type, String description});

/// Stock by weighted average cost (docs/04-domain/parts-and-stock.md, `tech-stock.json`).
abstract final class StockRules {
  /// The same on every phone, and the same as in the price book.
  static String itemId(StockPart part) =>
      PriceBookRules.entryId(PriceBookRules.partKey(part.category, part.model, part.type, part.description));

  /// Cost of one, shipping included.
  static Money unitCost(Money total, int quantity) => total.ratio(1, quantity);

  static Money value(TechStockItem item) => item.avgUnitCostCents * max(item.quantityOnHand, 0);

  static bool isLow(TechStockItem item) => switch (item.lowStockThreshold) {
    final threshold? => item.quantityOnHand <= threshold,
    null => false,
  };

  /// Units that cost 0 to the next work order.
  static int expensed(TechStockItem item) => max(item.expensedQuantity, 0);

  static bool isArchived(TechStockItem item) => item.archived ?? false;

  /// A lot, and not a part that came from a work order.
  static bool isLot(TechStockMovement movement) =>
      movement.kind == TechStockMovementKind.stockIn && movement.partId == null && movement.undoes == null;

  /// Taking something back also takes back its weight in the average.
  static TechStockItem apply(TechStockItem item, TechStockMovement movement) {
    final TechStockItem(quantityOnHand: before, avgUnitCostCents: average) = item;
    final TechStockMovement(:quantity, unitCostCents: cost) = movement;
    final after = before + quantity;
    var avg = average;
    if (movement.kind == TechStockMovementKind.stockIn || movement.undoes != null) {
      final value = average * before + cost * quantity;
      if (quantity > 0) {
        avg = before <= 0 ? cost : value.ratio(1, after);
      } else if (after > 0 && !value.isNegative) {
        avg = value.ratio(1, after);
      }
    }
    final expensed = item.expensedQuantity + quantity.sign * (movement.expensedUnits ?? 0);
    return item.copyWith(
      quantityOnHand: after,
      avgUnitCostCents: avg,
      expensedQuantity: expensed,
      expensedWoIds: expensed <= 0 ? null : item.expensedWoIds,
    );
  }

  /// [item] with its totals added up again from all its [movements], without the ones taken back.
  static TechStockItem recalculated(TechStockItem item, Iterable<Doc<TechStockMovement>> movements) {
    final undone = {for (final movement in movements) ?movement.value.undoes};
    final counted = [
      for (final movement in movements)
        if (movement.value.undoes == null && !undone.contains(movement.id)) movement,
    ]..sort(inOrder);
    var after = item.copyWith(quantityOnHand: 0, avgUnitCostCents: Money.zero, expensedQuantity: 0);
    for (final movement in counted) {
      after = apply(after, movement.value);
    }
    return after.copyWith(expensedWoIds: after.expensedQuantity <= 0 ? null : item.expensedWoIds);
  }

  static int inOrder(Doc<TechStockMovement> a, Doc<TechStockMovement> b) {
    final order = a.value.at.compareTo(b.value.at);
    return order == 0 ? a.id.compareTo(b.id) : order;
  }

  /// `{partId}-1`, `{partId}-2`… The same on two phones that make the same change: the server takes
  /// only one of them.
  static String nextId(String partId, String? last) =>
      '$partId-${last == null ? 1 : int.parse(last.substring(last.lastIndexOf('-') + 1)) + 1}';

  static bool matches(TechStockItem item, String query) {
    final text = normalizeText('${item.description} ${item.model ?? ''}');
    return normalizeText(query).split(' ').every(text.contains);
  }
}

/// The stock while one change is being made: what it takes and puts back adds up in [writes].
final class Stock {
  Stock(Iterable<Doc<TechStockItem>>? items, {required this.at, required this.on, this.woId, this.claimed = const {}})
    : _items = items == null ? null : {for (final item in items) item.id: item.value};

  /// Null while it is not known on this phone.
  final Map<String, TechStockItem>? _items;
  final DateTime at;
  final LisbonDate on;
  final String? woId;

  /// Parts with a claim to their supplier: they are faulty, and never go back.
  final Set<String> claimed;
  final writes = <StockWrite>[];

  TechStockItem? operator [](String id) => (_items ?? (throw const RefusedException(Refusal.needsConnection)))[id];

  /// The units of [part] come from the item [itemId], the ones already expensed first (RF-TECH-21, 71).
  TechPart take(String partId, TechPart part, String itemId) {
    final item = this[itemId];
    if (item == null) throw const RefusedException(Refusal.workOrderChanged);
    final units = min(StockRules.expensed(item), part.quantity);
    final id = StockRules.nextId(partId, part.stockMovementId);
    _add(
      id,
      _movement(
        itemId,
        TechStockMovementKind.stockOut,
        -part.quantity,
        item.avgUnitCostCents,
        expensed: units,
        partId: partId,
      ),
    );
    return part.copyWith(
      source: TechPartSource.stock,
      state: TechPartState.received,
      receivedOn: part.receivedOn ?? on,
      installedOn: null,
      unitCostCents: item.avgUnitCostCents,
      stockItemId: itemId,
      stockMovementId: id,
      expensedUnits: units == 0 ? null : units,
      expensedWoIds: units == 0 ? null : item.expensedWoIds,
    );
  }

  /// What [take] took goes back as it left.
  TechPart putBack(String partId, TechPart part) {
    if (claimed.contains(partId)) throw const RefusedException(Refusal.partHasClaim);
    final id = _undo(
      partId,
      part,
      part.quantity,
      expensed: part.expensedUnits ?? 0,
      expensedWoIds: part.expensedWoIds ?? const [],
    );
    return part.copyWith(state: TechPartState.backToStock, stockMovementId: id);
  }

  /// A bought part of a cancelled work order: its cost is already the loss of that one.
  TechPart keep(String partId, TechPart part, DeviceCategory category) {
    final itemId = part.priceBookId;
    final id = StockRules.nextId(partId, part.stockMovementId);
    _add(
      id,
      _movement(
        itemId,
        TechStockMovementKind.stockIn,
        part.quantity,
        part.unitCostCents,
        expensed: part.quantity,
        partId: partId,
      ),
      whenNew: _new((category: category, model: part.model, type: part.partType, description: part.description)),
      expensedWoIds: [?woId],
    );
    return part.copyWith(
      state: TechPartState.keptInInventory,
      stockItemId: itemId,
      stockMovementId: id,
      keepOnArrival: null,
    );
  }

  /// What a supplier sent instead of [part], which was already counted once: it costs 0 to the next
  /// repair, and the average stays. [last] is the last movement of the same claim. Returns the item and
  /// the movement.
  ({String itemId, String movementId}) addReplacement(
    String partId,
    TechPart part,
    DeviceCategory category, {
    String? last,
  }) {
    final itemId = part.stockItemId ?? part.priceBookId;
    final id = StockRules.nextId('claim-$partId', last);
    _add(
      id,
      _movement(
        itemId,
        TechStockMovementKind.stockIn,
        part.quantity,
        this[itemId]?.avgUnitCostCents ?? part.unitCostCents,
        expensed: part.quantity,
        partId: partId,
      ),
      whenNew: _new((category: category, model: part.model, type: part.partType, description: part.description)),
      expensedWoIds: [?woId],
    );
    return (itemId: itemId, movementId: id);
  }

  /// It did not arrive after all. Refused when it was already used. Returns the movement.
  String removeReplacement(String partId, String itemId, int quantity, {required String last}) {
    final item = this[itemId];
    if (item == null || min(item.quantityOnHand, item.expensedQuantity) < quantity) {
      throw const RefusedException(Refusal.stockUsed);
    }
    final id = StockRules.nextId('claim-$partId', last);
    _add(
      id,
      _movement(
        itemId,
        TechStockMovementKind.stockOut,
        -quantity,
        item.avgUnitCostCents,
        expensed: quantity,
        partId: partId,
        undoes: last,
      ),
    );
    return id;
  }

  /// The stock still has all of it, at 0.
  bool canTakeBack(TechPart part) {
    final item = this[part.stockItemId!];
    return item != null && min(item.quantityOnHand, item.expensedQuantity) >= part.quantity;
  }

  /// What [keep] kept returns to its work order, with its cost.
  TechPart takeBack(String partId, TechPart part) {
    if (!canTakeBack(part)) throw const RefusedException(Refusal.stockUsed);
    final id = _undo(partId, part, -part.quantity, expensed: part.quantity);
    return part.copyWith(state: TechPartState.received, installedOn: null, stockItemId: null, stockMovementId: id);
  }

  /// Takes back [write], made a moment ago. [last] is the last movement of its part since then. Returns
  /// the id of the new one.
  String revert(StockWrite write, {String? last}) {
    final TechStockMovement(:quantity, :unitCostCents, :expensedUnits, :undoes, :itemId, :partId) = write.movement;
    if (quantity > 0 && undoes == null) {
      final item = this[itemId];
      if (item == null || min(item.quantityOnHand, item.expensedQuantity) < quantity) {
        throw const RefusedException(Refusal.stockUsed);
      }
    }
    final id = StockRules.nextId(partId!, last ?? write.id);
    _add(
      id,
      _movement(
        itemId,
        quantity > 0 ? TechStockMovementKind.stockOut : TechStockMovementKind.stockIn,
        -quantity,
        unitCostCents,
        expensed: expensedUnits ?? 0,
        partId: partId,
        undoes: undoes == null ? write.id : null,
      ),
      expensedWoIds: write.before?.expensedWoIds ?? const [],
    );
    return id;
  }

  /// A lot that was bought, or was already at home (RF-TECH-20). [id] is the one of the movement.
  void buy(
    String id,
    StockPart part, {
    required int quantity,
    required Money total,
    required LisbonDate boughtOn,
    String? supplierId,
    String? supplierName,
    String? fundingKey,
  }) => _add(
    id,
    _movement(
      StockRules.itemId(part),
      TechStockMovementKind.stockIn,
      quantity,
      StockRules.unitCost(total, quantity),
    ).copyWith(
      movedOn: boughtOn,
      totalCents: total,
      supplierId: supplierId,
      supplierName: supplierName,
      fundingKey: fundingKey,
    ),
    whenNew: _new(part),
  );

  /// Count or breakage: the average stays. What is already expensed only goes when nothing else is left.
  void adjust(String id, String itemId, int quantity, {required String reason}) {
    final item = this[itemId]!;
    final units = quantity < 0
        ? max<int>(StockRules.expensed(item) - max<int>(item.quantityOnHand + quantity, 0), 0)
        : 0;
    _add(
      id,
      _movement(
        itemId,
        TechStockMovementKind.adjust,
        quantity,
        item.avgUnitCostCents,
        expensed: units,
      ).copyWith(note: reason),
    );
  }

  String _undo(String partId, TechPart part, int quantity, {int expensed = 0, List<String> expensedWoIds = const []}) {
    final last = part.stockMovementId!;
    final id = StockRules.nextId(partId, last);
    _add(
      id,
      _movement(
        part.stockItemId!,
        quantity > 0 ? TechStockMovementKind.stockIn : TechStockMovementKind.stockOut,
        quantity,
        part.unitCostCents,
        expensed: expensed,
        partId: partId,
        undoes: last,
      ),
      expensedWoIds: expensedWoIds,
    );
    return id;
  }

  TechStockMovement _movement(
    String itemId,
    TechStockMovementKind kind,
    int quantity,
    Money unitCost, {
    int expensed = 0,
    String? partId,
    String? undoes,
  }) => TechStockMovement(
    itemId: itemId,
    kind: kind,
    quantity: quantity,
    unitCostCents: unitCost,
    expensedUnits: expensed == 0 ? null : expensed,
    undoes: undoes,
    movedOn: on,
    at: at,
    woId: partId == null ? null : woId,
    partId: partId,
    schemaVersion: 1,
  );

  void _add(String id, TechStockMovement movement, {TechStockItem? whenNew, List<String> expensedWoIds = const []}) {
    final before = this[movement.itemId];
    final item = before ?? whenNew;
    if (item == null) throw const RefusedException(Refusal.workOrderChanged);
    final isIn = movement.quantity > 0;
    // A kept part that returns to its work order is not one of its units any more.
    final left = !isIn && movement.undoes != null ? movement.woId : null;
    final moved = StockRules.apply(item, movement);
    final from = [
      for (final id in _joined(moved.expensedWoIds ?? const [], isIn ? expensedWoIds : const []))
        if (id != left) id,
    ];
    final after = moved.copyWith(
      // With units again, it is in use.
      archived: isIn ? null : moved.archived,
      expensedWoIds: moved.expensedQuantity <= 0 || from.isEmpty ? null : from,
    );
    _items![movement.itemId] = after;
    writes.add((id: id, movement: movement, before: before, after: after));
  }

  static List<String> _joined(List<String> known, List<String> added) {
    final all = {...known, ...added}.toList();
    return all.length > 20 ? all.sublist(all.length - 20) : all;
  }

  static TechStockItem _new(StockPart part) => TechStockItem(
    category: part.category,
    model: part.model.trim().isEmpty ? null : part.model.trim(),
    partType: part.type,
    description: part.description.trim(),
    quantityOnHand: 0,
    avgUnitCostCents: Money.zero,
    expensedQuantity: 0,
    schemaVersion: 1,
  );
}
