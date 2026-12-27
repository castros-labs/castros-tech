import 'package:castros_contracts/castros_contracts.dart';

import '../alerts/alert_rules.dart';
import '../parts/closure_rules.dart';
import '../payments/payment_rules.dart';
import 'work_order_rules.dart';

/// What the owner can look for on the bench. "Hoje" counts with the same filters, so a number there
/// is always the list that it opens. The names are in the address of that list.
enum BenchFilter {
  ready,
  unpaid,
  depositToRefund,
  late,
  arriving,
  stalled,
  undecided,
  receivable,
  refunds;

  /// Under "Atenção", in this order (RF-TECH-90).
  static const attention = [ready, unpaid, depositToRefund, late, arriving, stalled, undecided];

  bool has(TechWorkOrder order, {required LisbonDate today, required TechAlerts days}) => switch (this) {
    ready => order.status == WoStatus.ready,
    unpaid => PaymentRules.isOverdue(order),
    depositToRefund => PaymentRules.owesDeposit(order),
    late => AlertRules.has(AlertKind.partOrderLate, order, today: today, days: days),
    arriving => (order.openOrders ?? const <String, TechOpenOrder>{}).values.any((part) => part.expectedOn == today),
    stalled => AlertRules.has(AlertKind.woStalled, order, today: today, days: days),
    undecided => order.status == WoStatus.closed && ClosureRules.needsDecision(order),
    receivable => PaymentRules.receivable(order) != null,
    refunds => ClosureRules.awaitsRefund(order),
  };
}
