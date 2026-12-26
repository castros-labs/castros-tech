import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/doc.dart';

import '../../domain/payments/payment_rules.dart';
import '../../domain/refusal.dart';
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
  const WorkOrderActions(this._repository, this._now, this._today);

  final WorkOrderRepository _repository;
  final DateTime Function() _now;
  final LisbonDate Function() _today;

  /// What it did, for [undo]. Going back to "Aguarda Aprovação" also takes back the approval, and
  /// [parts] are the ones of the work order.
  QuoteOutcome changeStatus(Doc<TechWorkOrder> order, StatusChange change, {Iterable<Doc<TechPart>> parts = const []}) {
    final at = _now();
    final changed = WorkOrderRules.apply(order.value, change, at: at, today: _today());
    var outcome = (order: changed, parts: const <PartEdit>[]);
    if (change.to == WoStatus.awaitingApproval && QuoteRules.isApproved(changed)) {
      QuoteActions.checkKnown(order.value, parts);
      outcome = QuoteRules.takeBackApproval(changed, parts, at: at);
    }
    _repository.update(
      order,
      outcome.order,
      history: (add: changed.statusHistory.last, remove: null),
      parts: outcome.parts,
    );
    return outcome;
  }

  /// Takes back the change that turned [before] into [after]. [current] is the one stored now: when
  /// its state changed again meanwhile, nothing is undone.
  void undo(Doc<TechWorkOrder>? current, {required TechWorkOrder before, required QuoteOutcome outcome}) {
    final after = outcome.order;
    if (current == null ||
        current.value.status != after.status ||
        current.value.quote != after.quote ||
        current.value.lastStatusChangeAt != after.lastStatusChangeAt) {
      throw const RefusedException(Refusal.workOrderChanged);
    }
    // Only what the change wrote: the rest may have been edited since, and payments recorded.
    final restored = current.value.copyWith(
      status: before.status,
      statusHistory: before.statusHistory,
      lastStatusChangeAt: before.lastStatusChangeAt,
      resolution: current.value.resolution == after.resolution ? before.resolution : current.value.resolution,
      quote: before.quote,
      quoteInternal: before.quoteInternal,
      quoteDraft: before.quoteDraft,
      previousQuote: before.previousQuote,
      partsCostCents: before.partsCostCents,
      partsClientCents: before.partsClientCents,
      shippingCostCents: before.shippingCostCents,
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
      PaymentRules.withSummary(restored),
      history: (add: null, remove: after.statusHistory.last),
      parts: [
        for (final (:id, before: old, after: changed) in outcome.parts)
          (id: id, before: changed, after: old ?? changed.copyWith(deletedAt: _now())),
      ],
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

  Future<void> delete(String id) => _repository.delete(id);
  Future<int?> nextNumber() => _repository.nextNumber();
  Future<void> setFirstNumber(int number) => _repository.setFirstNumber(number);

  static String? _text(String text) => text.trim().isEmpty ? null : text.trim();
}
