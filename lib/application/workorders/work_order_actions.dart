import 'dart:math';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/doc.dart';

import '../../domain/bridge/bridge_rules.dart';
import '../../domain/parts/closure_rules.dart';
import '../../domain/parts/part_rules.dart';
import '../../domain/payments/payment_rules.dart';
import '../../domain/refusal.dart';
import '../../domain/stock/stock_rules.dart';
import '../../domain/workorders/quote_rules.dart';
import '../../domain/workorders/work_order_rules.dart';
import '../quotes/quote_actions.dart';
import 'work_order_repository.dart';

/// Fields of the form. Empty text is "not given"; the price and the delivery only exist once
/// delivered.
typedef WorkOrderDraft = ({
  String problem,
  String damage,
  String diagnosis,
  String resolution,
  LisbonDate receivedOn,
  bool hasWarranty,
  int warrantyDays,
  Money? finalPrice,
});

/// Use cases of a work order after its intake (RF-TECH-09, 10, 13…15). A refused change throws
/// [RefusedException].
final class WorkOrderActions {
  const WorkOrderActions(this._repository, this._now, this._today, this._random);

  final WorkOrderRepository _repository;
  final DateTime Function() _now;
  final LisbonDate Function() _today;
  final Random _random;

  /// What it did, for [undo]. Going back to "Aguarda Aprovação" also takes back the approval, and
  /// a repair that is ready has the parts that were here installed. Cancelling it sends the [parts] of
  /// the work order to their [destinations], and reopening it brings back the ones that still can.
  WorkOrderOutcome changeStatus(
    Doc<TechWorkOrder> order,
    StatusChange change, {
    Iterable<Doc<TechPart>> parts = const [],
    DocList<TechStockItem>? items,
    Set<String> claimed = const {},
    Destinations destinations = ClosureRules.later,
  }) {
    final at = _now();
    final stock = Stock(items?.docs, at: at, on: _today(), woId: order.id, claimed: claimed);
    final changed = WorkOrderRules.apply(order.value, change, at: at, today: _today());
    WorkOrderOutcome outcome = (order: changed, parts: const [], stock: const []);
    var events = const <BridgeWrite>[];
    if (change.to == WoStatus.awaitingApproval && QuoteRules.isApproved(changed)) {
      QuoteActions.checkKnown(order.value, parts);
      outcome = QuoteRules.takeBackApproval(changed, parts, at: at, stock: stock);
    } else if (change.to == WoStatus.closed) {
      QuoteActions.checkKnown(order.value, parts);
      final shipments = ClosureRules.shipments(order.id, destinations.returns, at: at, random: _random);
      outcome = ClosureRules.settle(changed, parts, stock: stock, keep: destinations.keep, shipments: shipments);
      events = _shipped(order, shipments);
    } else if (order.value.status == WoStatus.closed) {
      QuoteActions.checkKnown(order.value, parts);
      outcome = ClosureRules.reopen(changed, parts, stock: stock);
    } else if (WorkOrderRules.finishesRepair(order.value.status, change.to)) {
      outcome = (order: changed, parts: PartRules.installAll(parts, change.deliveredOn ?? _today()), stock: const []);
    }
    _repository.update(
      order,
      outcome.order,
      history: (add: changed.statusHistory.last, remove: null),
      parts: outcome.parts,
      stock: outcome.stock,
      events: events,
    );
    return outcome;
  }

  /// The destination of the bought parts, when it was left for later.
  void decide(
    Doc<TechWorkOrder>? order,
    Iterable<Doc<TechPart>> parts,
    Destinations destinations, {
    required DocList<TechStockItem>? items,
    Set<String> claimed = const {},
  }) {
    if (order == null) throw const RefusedException(Refusal.workOrderChanged);
    QuoteActions.checkKnown(order.value, parts);
    final at = _now();
    final stock = Stock(items?.docs, at: at, on: _today(), woId: order.id, claimed: claimed);
    final shipments = ClosureRules.shipments(order.id, destinations.returns, at: at, random: _random);
    final outcome = ClosureRules.settle(
      order.value,
      parts,
      stock: stock,
      keep: destinations.keep,
      shipments: shipments,
    );
    _repository.update(
      order,
      outcome.order,
      parts: outcome.parts,
      stock: outcome.stock,
      events: _shipped(order, shipments),
    );
  }

  static List<BridgeWrite> _shipped(Doc<TechWorkOrder> order, Map<String, TechReturnShipment> shipments) => [
    for (final shipment in shipments.values)
      ...BridgeRules.shipment(
        woId: order.id,
        woNumber: WorkOrderRules.number(order.value),
        before: null,
        after: shipment,
        current: (_) => null,
      ),
  ];

  /// Takes back the change that turned [before] into [after]. [current] is the one stored now: when
  /// its state changed again meanwhile, nothing is undone.
  void undo(
    Doc<TechWorkOrder>? current, {
    required TechWorkOrder before,
    required WorkOrderOutcome outcome,
    DocList<TechStockItem>? items,
  }) {
    final after = outcome.order;
    if (current == null ||
        current.value.status != after.status ||
        current.value.quote != after.quote ||
        current.value.lastStatusChangeAt != after.lastStatusChangeAt) {
      throw const RefusedException(Refusal.workOrderChanged);
    }
    // Only what the change wrote: the rest may have been edited since, and payments or purchases
    // recorded.
    final at = _now();
    final stock = Stock(items?.docs, at: at, on: _today(), woId: current.id);
    final movements = <String, String>{};
    for (final write in outcome.stock.reversed) {
      final partId = write.movement.partId!;
      movements[partId] = stock.revert(write, last: movements[partId]);
    }
    final parts = [
      for (final (:id, before: old, after: changed) in outcome.parts)
        if (old ?? changed.copyWith(deletedAt: at) case final restored)
          (
            id: id,
            before: changed,
            // The stock already used the number of the last movement.
            after: movements.containsKey(id) ? restored.copyWith(stockMovementId: movements[id]) : restored,
          ),
    ];
    bool isUntouched(Object? Function(TechWorkOrder order) cost) => cost(current.value) == cost(after);
    final restored = current.value.copyWith(
      status: before.status,
      statusHistory: before.statusHistory,
      lastStatusChangeAt: before.lastStatusChangeAt,
      resolution: current.value.resolution == after.resolution ? before.resolution : current.value.resolution,
      quote: before.quote,
      quoteInternal: before.quoteInternal,
      quoteDraft: before.quoteDraft,
      previousQuote: before.previousQuote,
      partsCostCents: isUntouched((order) => order.partsCostCents)
          ? before.partsCostCents
          : current.value.partsCostCents,
      partsClientCents: before.partsClientCents,
      shippingCostCents: isUntouched((order) => order.shippingCostCents)
          ? before.shippingCostCents
          : current.value.shippingCostCents,
      warrantyCost: isUntouched((order) => order.warrantyCost) ? before.warrantyCost : current.value.warrantyCost,
      shippingClientCents: before.shippingClientCents,
      finalPriceCents: before.finalPriceCents,
      laborCents: before.laborCents,
      deliveredOn: before.deliveredOn,
      redeliveredOn: before.redeliveredOn,
      repairWarranty: before.repairWarranty,
      warrantyReopenCount: before.warrantyReopenCount,
      closure: before.closure,
    );
    _repository.update(
      current,
      PartRules.withOpenOrders(PaymentRules.withSummary(restored), parts),
      history: (add: null, remove: after.statusHistory.last),
      parts: parts,
      stock: stock.writes,
    );
  }

  void edit(Doc<TechWorkOrder> before, WorkOrderDraft draft) {
    final order = before.value;
    var warranty = order.repairWarranty.copyWith(enabled: draft.hasWarranty, days: draft.warrantyDays);
    if (warranty != order.repairWarranty) {
      // Counted again from the delivery that started it.
      final start = order.repairWarranty.until?.addDays(-order.repairWarranty.days) ?? order.deliveredOn;
      if (start != null) warranty = WorkOrderRules.startWarranty(warranty, start);
    }
    final after = order.copyWith(
      reportedProblem: draft.problem.trim(),
      visibleDamage: _text(draft.damage),
      diagnosis: _text(draft.diagnosis),
      resolution: _text(draft.resolution),
      receivedOn: draft.receivedOn,
      repairWarranty: warranty,
    );
    final price = draft.finalPrice;
    _repository.update(
      before,
      price == null || price == order.finalPriceCents ? after : WorkOrderRules.withPrice(after, price),
    );
  }

  Future<int?> nextNumber() => _repository.nextNumber();
  Future<void> setFirstNumber(int number) => _repository.setFirstNumber(number);

  static String? _text(String text) => text.trim().isEmpty ? null : text.trim();
}
