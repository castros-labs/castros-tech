import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/doc.dart';

import '../../domain/refusal.dart';
import '../../domain/workorders/work_order_rules.dart';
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

  /// The work order after the change, for [undo].
  TechWorkOrder changeStatus(Doc<TechWorkOrder> order, StatusChange change) {
    final after = WorkOrderRules.apply(order.value, change, at: _now(), today: _today());
    _repository.update(order, after, history: (add: after.statusHistory.last, remove: null));
    return after;
  }

  /// Takes back the change that turned [before] into [after]. [current] is the one stored now: when
  /// its state changed again meanwhile, nothing is undone.
  void undo(Doc<TechWorkOrder>? current, {required TechWorkOrder before, required TechWorkOrder after}) {
    if (current == null ||
        current.value.status != after.status ||
        current.value.lastStatusChangeAt != after.lastStatusChangeAt) {
      throw const RefusedException(Refusal.workOrderChanged);
    }
    // Only what the change wrote: the rest may have been edited since.
    final restored = current.value.copyWith(
      status: before.status,
      statusHistory: before.statusHistory,
      lastStatusChangeAt: before.lastStatusChangeAt,
      resolution: current.value.resolution == after.resolution ? before.resolution : current.value.resolution,
      finalPriceCents: before.finalPriceCents,
      laborCents: before.laborCents,
      deliveredOn: before.deliveredOn,
      redeliveredOn: before.redeliveredOn,
      repairWarranty: before.repairWarranty,
      warrantyReopenCount: before.warrantyReopenCount,
      closure: before.closure,
      payment: before.payment,
    );
    _repository.update(current, restored, history: (add: null, remove: after.statusHistory.last));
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
