import 'dart:math';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/doc.dart';

import '../price_book/price_book_rules.dart';
import '../refusal.dart';
import '../stock/stock_rules.dart';
import '../workorders/work_order_rules.dart';

/// A part before and after a change. [before] is null when it is new.
typedef PartEdit = ({String id, TechPart? before, TechPart after});

/// A work order, its parts and the stock after a change that touches them.
typedef WorkOrderOutcome = ({TechWorkOrder order, List<PartEdit> parts, List<StockWrite> stock});

/// A purchase as the owner typed it. Empty text is "not given".
typedef PurchaseDraft = ({
  String? supplierId,
  String? supplierName,
  TechSupplierWarranty? warranty,
  LisbonDate orderedOn,

  /// Null while it is on its way.
  LisbonDate? receivedOn,
  LisbonDate? expectedOn,
  String orderRef,
  String tracking,

  /// Null: already paid, castros-finance is not told.
  String? fundingKey,
  Money shipping,

  /// What each part really cost, by id. The first one carries the shipping.
  Map<String, Money> unitCosts,
});

/// A part added outside the quote. [stockItemId]: taken from the stock.
typedef ExtraDraft = ({
  TechPartType type,
  String description,
  String model,
  int quantity,
  Money unitCost,
  String? stockItemId,
});

/// Parts from the purchase to the installation (docs/04-domain/parts-and-stock.md,
/// `tech-part-orders.json`).
abstract final class PartRules {
  static const lateDays = 14;
  static const allHere = 'Todas as peças rececionadas';

  /// The parts still at the work order.
  static Iterable<Doc<TechPart>> current(Iterable<Doc<TechPart>> parts) =>
      parts.where((part) => part.value.deletedAt == null);

  static bool isBought(TechPart part) => part.orderedOn != null;
  static bool isDropped(TechPart part) => part.isDropped ?? false;
  static bool isExtra(TechPart part) => part.isExtra ?? false;

  static bool isHere(TechPart part) => part.state == TechPartState.received || part.state == TechPartState.installed;

  static bool isFromStock(TechPart part) => part.source == TechPartSource.stock;

  /// Bought for a work order that was cancelled, or already here, and the owner still has to say what
  /// happens to it.
  static bool isUndecided(TechPart part) =>
      part.deletedAt == null &&
      !isFromStock(part) &&
      (part.state == TechPartState.ordered || isHere(part)) &&
      !(part.keepOnArrival ?? false);

  /// Still to buy.
  static bool isPlanned(TechPart part) => part.deletedAt == null && part.state == TechPartState.planned;

  /// The repair cannot start without it. What a new quote left out holds nothing.
  static bool isAwaited(TechPart part) =>
      part.deletedAt == null &&
      !isDropped(part) &&
      (part.state == TechPartState.planned || part.state == TechPartState.ordered);

  /// Last day of the supplier warranty (RF-TECH-18). Months are clamped to the end of the month.
  static LisbonDate? warrantyUntil(LisbonDate? receivedOn, TechSupplierWarranty? warranty) {
    if (receivedOn == null || warranty == null) return null;
    if (warranty.unit == TechWarrantyUnit.days) return receivedOn.addDays(warranty.value);
    final month = YearMonth(receivedOn.year, receivedOn.month).addMonths(warranty.value);
    return LisbonDate(month.year, month.month, min(receivedOn.day, month.lengthInDays));
  }

  /// RF-TECH-85.
  static bool isLate(TechOpenOrder order, LisbonDate today) => switch (order.expectedOn) {
    final expected? => today.isAfter(expected),
    null => order.orderedOn.daysUntil(today) >= lateDays,
  };

  static bool hasLateOrder(TechWorkOrder order, LisbonDate today) =>
      (order.openOrders ?? const <String, TechOpenOrder>{}).values.any((part) => isLate(part, today));

  /// Cost of the parts and of the shipping. While a part of the quote is still to buy, its shipping
  /// is at least the one of the quote; the others always add theirs. Cancelled, only what was bought or
  /// was already here counts. What comes from the stock costs its average, or 0 when a cancelled work
  /// order already booked it (`costs` of `tech-cancelled-parts.json`).
  ///
  /// `warranty` is the part of them that came after the first delivery.
  static ({Money parts, Money shipping, TechWarrantyCost? warranty}) costs(
    TechWorkOrder order,
    Iterable<TechPart> parts,
  ) {
    final isClosed = order.status == WoStatus.closed;
    final all = [
      ...parts.where(
        (part) =>
            part.deletedAt == null &&
            part.state != TechPartState.backToStock &&
            !(isClosed && part.state == TechPartState.planned),
      ),
    ];
    final quoted = [...all.where((part) => !isDropped(part) && !isExtra(part))];
    Money shippingOf(Iterable<TechPart> parts) => Money.sum(parts.map((part) => part.shippingCents ?? Money.zero));
    var shipping = shippingOf(quoted);
    if (!isClosed && (quoted.any(isPlanned) || !quoted.any(isBought))) {
      final approved = order.quote?.approvedOn != null ? order.quoteInternal : order.previousQuote?.internal;
      final estimate = approved?.input.shippingCostCents ?? Money.zero;
      if (estimate > shipping) shipping = estimate;
    }
    final rework = [...all.where((part) => part.isWarrantyWork ?? false)];
    final warranty = TechWarrantyCost(partsCents: Money.sum(rework.map(cost)), shippingCents: shippingOf(rework));
    return (
      parts: Money.sum(all.map(cost)),
      shipping: shipping + shippingOf(all.where((part) => isDropped(part) || isExtra(part))),
      warranty: (warranty.partsCents + warranty.shippingCents).isZero ? null : warranty,
    );
  }

  static Money cost(TechPart part) => part.unitCostCents * (part.quantity - (part.expensedUnits ?? 0));

  /// [order] with the costs of its parts. The ones kept in it can be behind, when two phones bought
  /// something without a connection.
  static TechWorkOrder withCosts(TechWorkOrder order, Iterable<TechPart> parts) {
    final (parts: cost, :shipping, :warranty) = costs(order, parts);
    return order.copyWith(partsCostCents: cost, shippingCostCents: shipping, warrantyCost: warranty);
  }

  /// [parts] with [edits] made.
  static Iterable<TechPart> merged(Iterable<Doc<TechPart>> parts, List<PartEdit> edits) =>
      {for (final part in parts) part.id: part.value, for (final edit in edits) edit.id: edit.after}.values;

  /// What is on its way after [edits].
  static TechWorkOrder withOpenOrders(TechWorkOrder order, List<PartEdit> edits) {
    final open = {...?order.openOrders};
    for (final (:id, before: _, :after) in edits) {
      if (after.state == TechPartState.ordered && after.deletedAt == null) {
        open[id] = TechOpenOrder(
          description: after.description,
          orderedOn: after.orderedOn!,
          expectedOn: after.expectedOn,
        );
      } else {
        open.remove(id);
      }
    }
    return open.isEmpty && order.openOrders == null ? order : order.copyWith(openOrders: open);
  }

  /// Something was bought. What the owner already has at the counter arrives at once.
  static WorkOrderOutcome buy(
    TechWorkOrder order,
    Iterable<Doc<TechPart>> parts,
    PurchaseDraft draft, {
    required DateTime at,
  }) {
    final edits = <PartEdit>[];
    for (final id in draft.unitCosts.keys) {
      final part = _find(parts, id);
      if (isBought(part)) throw const RefusedException(Refusal.workOrderChanged);
      final arrivedOn = part.receivedOn ?? draft.receivedOn;
      edits.add((
        id: id,
        before: part,
        after: _purchased(part, id, draft, receivedOn: arrivedOn).copyWith(
          state: isHere(part)
              ? part.state
              : arrivedOn == null
              ? TechPartState.ordered
              : TechPartState.received,
        ),
      ));
    }
    return _settle(order, parts, edits, at: at, hasArrival: draft.receivedOn != null);
  }

  /// [draft] is the whole purchase of the part [id] as it should have been.
  static WorkOrderOutcome correct(
    TechWorkOrder order,
    Iterable<Doc<TechPart>> parts,
    String id,
    PurchaseDraft draft, {
    required DateTime at,
  }) {
    final part = _find(parts, id);
    if (!isBought(part)) throw const RefusedException(Refusal.workOrderChanged);
    final after = _purchased(part, id, draft, receivedOn: isHere(part) ? draft.receivedOn ?? part.receivedOn : null);
    return _settle(order, parts, [(id: id, before: part, after: after)], at: at);
  }

  /// The order was cancelled, or never existed. A part that is already here stays.
  static WorkOrderOutcome cancel(
    TechWorkOrder order,
    Iterable<Doc<TechPart>> parts,
    String id, {
    required DateTime at,
  }) {
    final part = _find(parts, id);
    if (!isBought(part)) throw const RefusedException(Refusal.workOrderChanged);
    final after = part.copyWith(
      state: isHere(part) ? part.state : TechPartState.planned,
      supplierId: null,
      supplierName: null,
      orderedOn: null,
      orderRef: null,
      trackingNumber: null,
      expectedOn: null,
      warranty: null,
      warrantyUntil: null,
      shippingCents: null,
      fundingKey: null,
      unitCostCents: _quotedCost(order, id) ?? part.unitCostCents,
      // Nothing is left of a part that was only kept because of its cost.
      deletedAt: isDropped(part) && !isHere(part) ? at : null,
    );
    return _settle(order, parts, [(id: id, before: part, after: after)], at: at);
  }

  /// With the last one the repair can start (RF-TECH-82).
  static WorkOrderOutcome arrive(
    TechWorkOrder order,
    Iterable<Doc<TechPart>> parts,
    String id, {
    required LisbonDate on,
    required DateTime at,
    required Stock stock,
  }) {
    final part = _find(parts, id);
    if (part.state != TechPartState.ordered) throw const RefusedException(Refusal.workOrderChanged);
    final arrived = part.copyWith(
      state: TechPartState.received,
      receivedOn: on,
      warrantyUntil: warrantyUntil(on, part.warranty),
    );
    // The work order was cancelled meanwhile.
    final after = part.keepOnArrival ?? false ? stock.keep(id, arrived, order.deviceSnapshot.category) : arrived;
    return _settle(order, parts, [(id: id, before: part, after: after)], at: at, hasArrival: true, stock: stock);
  }

  /// It did not arrive after all.
  static WorkOrderOutcome putBack(
    TechWorkOrder order,
    Iterable<Doc<TechPart>> parts,
    String id, {
    required DateTime at,
  }) {
    final part = _find(parts, id);
    if (part.state != TechPartState.received || isFromStock(part)) {
      throw const RefusedException(Refusal.workOrderChanged);
    }
    final after = part.copyWith(
      state: isBought(part) ? TechPartState.ordered : TechPartState.planned,
      receivedOn: null,
      warrantyUntil: null,
    );
    return _settle(order, parts, [(id: id, before: part, after: after)], at: at);
  }

  /// Used in the repair, or not after all. [on] is null when it was not.
  static WorkOrderOutcome setInstalled(
    TechWorkOrder order,
    Iterable<Doc<TechPart>> parts,
    String id, {
    required LisbonDate? on,
    required DateTime at,
  }) {
    final part = _find(parts, id);
    if (!isHere(part)) throw const RefusedException(Refusal.workOrderChanged);
    return _settle(order, parts, [_installed(id, part, on)], at: at);
  }

  /// The repair is ready: what was here is in it.
  static List<PartEdit> installAll(Iterable<Doc<TechPart>> parts, LisbonDate on) => [
    for (final Doc(:id, :value) in current(parts))
      if (value.state == TechPartState.received && !isDropped(value)) _installed(id, value, on),
  ];

  static PartEdit _installed(String id, TechPart part, LisbonDate? on) => (
    id: id,
    before: part,
    after: part.copyWith(state: on == null ? TechPartState.received : TechPartState.installed, installedOn: on),
  );

  /// A cost of the owner: the price for the client stays as it was.
  static WorkOrderOutcome addExtra(
    TechWorkOrder order,
    Iterable<Doc<TechPart>> parts,
    String id,
    ExtraDraft draft, {
    required DateTime at,
    required Stock stock,
  }) {
    if (!canAddExtra(order)) throw const RefusedException(Refusal.statusChange);
    final (:type, :description, :model, :quantity, :unitCost, :stockItemId) = draft;
    final part = TechPart(
      source: TechPartSource.purchase,
      state: TechPartState.planned,
      priceBookId: PriceBookRules.entryId(
        PriceBookRules.partKey(order.deviceSnapshot.category, model, type, description),
      ),
      partType: type,
      description: description,
      model: model,
      quantity: quantity,
      unitCostCents: unitCost,
      margin: const TechMargin(mode: TechMarginMode.price, value: 0),
      clientUnitCents: Money.zero,
      isGift: false,
      isExtra: true,
      isWarrantyWork: order.deliveredOn == null ? null : true,
      schemaVersion: 1,
    );
    final after = stockItemId == null ? part : stock.take(id, part, stockItemId);
    return _settle(order, parts, [(id: id, before: null, after: after)], at: at, stock: stock);
  }

  /// One still to buy comes from the stock after all.
  static WorkOrderOutcome useStock(
    TechWorkOrder order,
    Iterable<Doc<TechPart>> parts,
    String id,
    String itemId, {
    required DateTime at,
    required Stock stock,
  }) {
    final part = _find(parts, id);
    if (!isPlanned(part) || order.status == WoStatus.closed) throw const RefusedException(Refusal.workOrderChanged);
    final after = stock.take(id, part, itemId);
    return _settle(order, parts, [(id: id, before: part, after: after)], at: at, hasArrival: true, stock: stock);
  }

  static bool canReturnToStock(TechWorkOrder order, TechPart part) =>
      isFromStock(part) && isHere(part) && part.deletedAt == null && order.status != WoStatus.closed;

  /// It was not used after all. One of the quote is to buy again; one added by the owner leaves.
  static WorkOrderOutcome returnToStock(
    TechWorkOrder order,
    Iterable<Doc<TechPart>> parts,
    String id, {
    required DateTime at,
    required Stock stock,
  }) {
    final part = _find(parts, id);
    if (!canReturnToStock(order, part)) throw const RefusedException(Refusal.workOrderChanged);
    final back = stock.putBack(id, part);
    final after = isExtra(part)
        ? back.copyWith(deletedAt: at)
        : notFromStock(back)
              .copyWith(state: TechPartState.planned, unitCostCents: _quotedCost(order, id) ?? part.unitCostCents);
    return _settle(order, parts, [(id: id, before: part, after: after)], at: at, stock: stock);
  }

  /// To buy, or already here: nothing left of the stock but the number of its last movement.
  static TechPart notFromStock(TechPart part) => part.copyWith(
    source: TechPartSource.purchase,
    receivedOn: null,
    installedOn: null,
    stockItemId: null,
    expensedUnits: null,
    expensedWoIds: null,
  );

  static bool canAddExtra(TechWorkOrder order) => WorkOrderRules.isOpen(order.status);

  /// Only one added by the owner and not bought: the others leave with a new quote. One from the stock
  /// goes back to it.
  static bool canRemove(TechPart part) => isExtra(part) && !isBought(part) && !isFromStock(part);

  static WorkOrderOutcome remove(
    TechWorkOrder order,
    Iterable<Doc<TechPart>> parts,
    String id, {
    required DateTime at,
  }) {
    final part = _find(parts, id);
    if (!canRemove(part)) throw const RefusedException(Refusal.workOrderChanged);
    return _settle(
      order,
      parts,
      [(id: id, before: part, after: part.copyWith(deletedAt: at))],
      at: at,
      hasArrival: true,
    );
  }

  static TechPart _find(Iterable<Doc<TechPart>> parts, String id) =>
      current(parts).where((part) => part.id == id).firstOrNull?.value ??
      (throw const RefusedException(Refusal.workOrderChanged));

  static TechPart _purchased(TechPart part, String id, PurchaseDraft draft, {required LisbonDate? receivedOn}) {
    final hasShipping = draft.shipping.isPositive && id == draft.unitCosts.keys.first;
    return part.copyWith(
      supplierId: draft.supplierId,
      supplierName: draft.supplierName,
      orderedOn: draft.orderedOn,
      orderRef: _text(draft.orderRef),
      trackingNumber: _text(draft.tracking),
      expectedOn: draft.expectedOn,
      receivedOn: receivedOn,
      warranty: draft.warranty,
      warrantyUntil: warrantyUntil(receivedOn, draft.warranty),
      unitCostCents: draft.unitCosts[id],
      shippingCents: hasShipping ? draft.shipping : null,
      fundingKey: draft.fundingKey,
    );
  }

  /// The cost before it was bought.
  static Money? _quotedCost(TechWorkOrder order, String id) => (order.previousQuote?.internal ?? order.quoteInternal)
      ?.input
      .lines
      .where((line) => line.id == id)
      .firstOrNull
      ?.unitCostCents;

  static WorkOrderOutcome _settle(
    TechWorkOrder order,
    Iterable<Doc<TechPart>> parts,
    List<PartEdit> edits, {
    required DateTime at,
    bool hasArrival = false,
    Stock? stock,
  }) {
    final all = merged(parts, edits);
    final after = settled(order, all, edits);
    final canStart = hasArrival && order.status == WoStatus.awaitingParts && !all.any(isAwaited);
    return (
      order: canStart ? WorkOrderRules.enter(after, WoStatus.awaitingRepair, at: at, note: allHere) : after,
      parts: edits,
      stock: stock?.writes ?? const [],
    );
  }

  /// [order] with what follows from [all] its parts after [edits].
  static TechWorkOrder settled(TechWorkOrder order, Iterable<TechPart> all, List<PartEdit> edits) {
    final after = withOpenOrders(withCosts(order, all), edits);
    final closure = after.closure;
    return closure == null
        ? after
        : after.copyWith(closure: closure.copyWith(undecidedParts: all.where(isUndecided).length));
  }

  static String? _text(String text) => text.trim().isEmpty ? null : text.trim();
}
