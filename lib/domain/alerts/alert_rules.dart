import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/alerts.dart';
import 'package:castros_core/doc.dart';

import '../claims/claim_rules.dart';
import '../parts/part_rules.dart';
import '../payments/payment_rules.dart';
import '../workorders/work_order_rules.dart';

/// What a work order can wait for, the most urgent first. The names are part of the ids of the
/// notifications.
enum AlertKind {
  partOrderLate,
  woStalled,
  woReadyNotPicked,
  woDeliveredUnpaid,
  woClosedDepositToRefund,

  /// Of a claim, and not of a work order.
  claimStalled,
}

/// Alerts of the work orders and of the claims (RF-TECH-53, 54, 55, 85, 86; docs/04-domain/dashboards-alerts.md,
/// `tech-dates-alerts.json`). The bench, "Hoje" and the notifications all ask here.
abstract final class AlertRules {
  static const defaults = TechAlerts(stalledDays: 14, readyDays: 7, partLateDays: 14);

  /// The contract leaves it out while the owner did not change it.
  static const _claimStalledDays = 14;

  static int claimStalledDays(TechAlerts days) => days.claimStalledDays ?? _claimStalledDays;

  /// The first day on which nothing happened to [claim] for too long. Null once it is over.
  static LisbonDate? claimStart(TechClaim claim, TechAlerts days) =>
      ClaimRules.isOpen(claim) ? ClaimRules.lastStepOn(claim).addDays(claimStalledDays(days)) : null;

  static bool isStalled(TechClaim claim, {required LisbonDate today, required TechAlerts days}) =>
      switch (claimStart(claim, days)) {
        final start? => !today.isBefore(start),
        null => false,
      };

  /// Like [reminders]. [numberOf] is null for a work order that is not on this phone.
  static List<Alert<AlertKind>> claimReminders(
    Iterable<Doc<TechClaim>> claims, {
    required LisbonDate today,
    required TechAlerts days,
    required String? Function(String woId) numberOf,
    required String Function(AlertKind kind, String number, int days) titleOf,
    int horizon = horizonDays,
  }) => [
    for (final claim in claims)
      if ((claimStart(claim.value, days), numberOf(claim.value.woId)) case (final start?, final number?))
        for (var ahead = 0; ahead <= horizon; ahead++)
          if (today.addDays(ahead) case final date when _isDue(start, date))
            Alert(
              kind: AlertKind.claimStalled,
              sourceId: claim.id,
              targetId: claim.id,
              date: date,
              title: titleOf(AlertKind.claimStalled, number, ClaimRules.lastStepOn(claim.value).daysUntil(date)),
              offset: start.daysUntil(date) ~/ _repeatDays,
            ),
  ];

  /// How far ahead the notifications are scheduled: four weeks without opening the app.
  static const horizonDays = 28;
  static const _repeatDays = 7;

  /// The first day of each alert of [order], unless something changes before.
  static Map<AlertKind, LisbonDate> starts(TechWorkOrder order, TechAlerts days) {
    final changedOn = WorkOrderRules.dayOf(order.lastStatusChangeAt);
    final late = [
      for (final part in (order.openOrders ?? const <String, TechOpenOrder>{}).values)
        PartRules.lateFrom(part, days.partLateDays),
    ]..sort();
    final isReady = order.status == WoStatus.ready;
    return {
      if (late.isNotEmpty) AlertKind.partOrderLate: late.first,
      if (WorkOrderRules.isOpen(order.status) && !isReady) AlertKind.woStalled: changedOn.addDays(days.stalledDays),
      if (isReady) AlertKind.woReadyNotPicked: changedOn.addDays(days.readyDays),
      if (PaymentRules.isOverdue(order)) AlertKind.woDeliveredUnpaid: changedOn.addDays(1),
      if (PaymentRules.owesDeposit(order)) AlertKind.woClosedDepositToRefund: changedOn.addDays(1),
    };
  }

  static bool has(AlertKind kind, TechWorkOrder order, {required LisbonDate today, required TechAlerts days}) =>
      switch (starts(order, days)[kind]) {
        final start? => !today.isBefore(start),
        null => false,
      };

  /// The notifications from [today] on: every week until it is solved, and one a day at most for each
  /// work order. They never say whose it is, what it is or how much.
  static List<Alert<AlertKind>> reminders(
    Iterable<Doc<TechWorkOrder>> orders, {
    required LisbonDate today,
    required TechAlerts days,
    required String Function(AlertKind kind, String number, int daysInState) titleOf,
  }) => [
    for (final order in orders)
      if (starts(order.value, days) case final starts when starts.isNotEmpty)
        for (var ahead = 0; ahead <= horizonDays; ahead++)
          if (today.addDays(ahead) case final date)
            if (starts.entries.where((start) => _isDue(start.value, date)).firstOrNull case MapEntry(
              key: final kind,
              value: final start,
            ))
              Alert(
                kind: kind,
                sourceId: order.id,
                targetId: order.id,
                date: date,
                title: titleOf(kind, WorkOrderRules.number(order.value), WorkOrderRules.daysInState(order.value, date)),
                offset: start.daysUntil(date) ~/ _repeatDays,
              ),
  ];

  static bool _isDue(LisbonDate start, LisbonDate date) {
    final since = start.daysUntil(date);
    return since >= 0 && since % _repeatDays == 0;
  }
}
