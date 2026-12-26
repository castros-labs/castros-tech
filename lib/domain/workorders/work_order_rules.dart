import 'package:castros_contracts/castros_contracts.dart';

import '../refusal.dart';

typedef WoStatus = TechWorkOrderStatus;

/// What is missing for a change of state.
enum StatusIssue {
  notAllowed,
  needsReason,
  needsQuote,
  needsApproval,
  needsResolution,
  needsFinalPrice,
  priceNotMultipleOf5,
  needsConfirmation,
}

/// A change of state and what the owner answered on the way.
final class StatusChange {
  const StatusChange(
    this.to, {
    this.note,
    this.resolution,
    this.finalPrice,
    this.deliveredOn,
    this.partReplaced = false,
    this.closureReason,
    this.confirmed = false,
  });

  final WoStatus to;

  /// Kept in the history. Mandatory to go back.
  final String? note;
  final String? resolution;
  final Money? finalPrice;
  final LisbonDate? deliveredOn;

  /// In the work after a return in warranty: the warranty starts again.
  final bool partReplaced;
  final TechClosureReason? closureReason;

  /// The owner accepts a return after the warranty.
  final bool confirmed;
}

/// Life of a work order (docs/04-domain/wo-lifecycle.md, `tech-work-orders.json`).
abstract final class WorkOrderRules {
  static const mainStates = [
    WoStatus.received,
    WoStatus.diagnosing,
    WoStatus.awaitingApproval,
    WoStatus.awaitingParts,
    WoStatus.awaitingRepair,
    WoStatus.repairing,
    WoStatus.ready,
    WoStatus.delivered,
  ];

  /// Work done after a return in warranty.
  static const _rework = [WoStatus.delivered, WoStatus.inWarranty, WoStatus.ready, WoStatus.delivered];

  static const maxHistory = 50;
  static const defaultWarrantyDays = 90;
  static const stalledDays = 14;
  static const readyDays = 7;

  static bool isMultipleOf5(Money price) => price.cents % 500 == 0;

  /// Oldest first, also when two devices added to it.
  static List<TechStatusChange> history(TechWorkOrder order) =>
      [...order.statusHistory]..sort((a, b) => a.at.compareTo(b.at));

  /// The state it had before it was cancelled.
  static WoStatus beforeClosing(TechWorkOrder order) =>
      history(order).reversed
          .map((change) => change.status)
          .firstWhere((status) => status != WoStatus.closed, orElse: () => WoStatus.received);

  /// Null when the change can be made.
  static StatusIssue? check(TechWorkOrder order, StatusChange change, {required LisbonDate today}) {
    final (from, to) = (order.status, change.to);
    final hasReason = (change.note ?? '').trim().isNotEmpty || change.closureReason != null;
    final wasDelivered = order.deliveredOn != null;
    if (from == WoStatus.closed) return to == beforeClosing(order) ? null : StatusIssue.notAllowed;
    if (to == WoStatus.closed) {
      if (wasDelivered || from == WoStatus.delivered) return StatusIssue.notAllowed;
      return hasReason ? null : StatusIssue.needsReason;
    }
    if (from == WoStatus.delivered && to == WoStatus.inWarranty) {
      return change.confirmed || isCovered(order, today) ? null : StatusIssue.needsConfirmation;
    }
    final path = switch (from) {
      WoStatus.delivered => order.warrantyReopenCount == 0 ? mainStates : const <WoStatus>[],
      _ => wasDelivered ? _rework : mainStates,
    };
    final at = path.indexOf(from);
    if (at < 0 || from == to) return StatusIssue.notAllowed;
    // The approved quote is put back instead.
    if (from == WoStatus.awaitingApproval && to == WoStatus.diagnosing && order.previousQuote != null) {
      return StatusIssue.notAllowed;
    }
    if (at > 0 && path[at - 1] == to) return hasReason ? null : StatusIssue.needsReason;
    if (!path.skip(at + 1).contains(to)) return StatusIssue.notAllowed;
    if (!wasDelivered) {
      final quote = order.quote;
      if (to == WoStatus.awaitingApproval) return quote == null ? StatusIssue.needsQuote : null;
      final isLater = mainStates.indexOf(to) > mainStates.indexOf(WoStatus.awaitingApproval);
      if (quote != null && quote.approvedOn == null && isLater) return StatusIssue.needsApproval;
    }
    if (needsResolution(to) && (change.resolution ?? order.resolution ?? '').trim().isEmpty) {
      return StatusIssue.needsResolution;
    }
    if (to == WoStatus.delivered) {
      final price = change.finalPrice ?? order.finalPriceCents;
      if (price == null) return StatusIssue.needsFinalPrice;
      if (!isMultipleOf5(price)) return StatusIssue.priceNotMultipleOf5;
    }
    return null;
  }

  static bool needsResolution(WoStatus status) => status == WoStatus.ready || status == WoStatus.delivered;

  static bool isBack(TechWorkOrder order, WoStatus to) =>
      order.status != WoStatus.closed &&
      to != WoStatus.closed &&
      check(order, StatusChange(to), today: order.receivedOn) == StatusIssue.needsReason;

  /// Every state it can go to, whatever is still missing.
  static List<WoStatus> options(TechWorkOrder order) => [
    for (final status in WoStatus.values)
      if (check(order, StatusChange(status), today: order.receivedOn) case final issue
          when issue != StatusIssue.notAllowed &&
              // First the client approves the quote.
              !(issue == StatusIssue.needsApproval && needsResolution(status)))
        status,
  ];

  /// The usual next step. Approving the quote decides itself between waiting for parts and the repair.
  static WoStatus? next(TechWorkOrder order) => switch (order.status) {
    WoStatus.received => WoStatus.diagnosing,
    WoStatus.diagnosing => WoStatus.awaitingApproval,
    WoStatus.awaitingApproval || WoStatus.awaitingParts => WoStatus.awaitingRepair,
    WoStatus.awaitingRepair => WoStatus.repairing,
    WoStatus.repairing || WoStatus.inWarranty => WoStatus.ready,
    WoStatus.ready => WoStatus.delivered,
    WoStatus.delivered || WoStatus.closed => null,
  };

  /// [order] after [change]. Throws [RefusedException] when it cannot be made.
  static TechWorkOrder apply(
    TechWorkOrder order,
    StatusChange change, {
    required DateTime at,
    required LisbonDate today,
  }) {
    if (check(order, change, today: today) != null) throw const RefusedException(Refusal.statusChange);
    final to = change.to;
    final (from, wasDelivered) = (order.status, order.deliveredOn != null);
    var after = enter(
      order.copyWith(resolution: _text(change.resolution) ?? order.resolution),
      to,
      at: at,
      note: _text(change.note),
    );
    if (to == WoStatus.closed) {
      after = after.copyWith(
        closure: TechClosure(
          outcome: TechClosureOutcome.cancelled,
          reason: change.closureReason ?? TechClosureReason.other,
          note: change.closureReason == null || change.closureReason == TechClosureReason.other
              ? _text(change.note)
              : null,
          closedOn: today,
        ),
      );
    } else if (from == WoStatus.closed) {
      after = after.copyWith(closure: null);
    } else if (from == WoStatus.delivered && to == WoStatus.inWarranty) {
      after = after.copyWith(warrantyReopenCount: order.warrantyReopenCount + 1);
    } else if (from == WoStatus.inWarranty && to == WoStatus.delivered) {
      // It never came back: it was a mistake.
      after = after.copyWith(warrantyReopenCount: order.warrantyReopenCount - 1);
    } else if (from == WoStatus.delivered) {
      // It was not delivered after all.
      after = after.copyWith(deliveredOn: null, repairWarranty: _until(order.repairWarranty, null));
    } else if (to == WoStatus.delivered) {
      final on = change.deliveredOn ?? today;
      after = after.copyWith(
        deliveredOn: wasDelivered ? order.deliveredOn : on,
        redeliveredOn: wasDelivered ? on : null,
        repairWarranty: !wasDelivered || change.partReplaced
            ? startWarranty(order.repairWarranty, on)
            : order.repairWarranty,
      );
      after = withPrice(after, change.finalPrice ?? order.finalPriceCents!);
    }
    return after.copyWith(payment: _payment(after));
  }

  /// [order] in the state [to], with its entry in the history and nothing else changed.
  static TechWorkOrder enter(TechWorkOrder order, WoStatus to, {required DateTime at, String? note}) {
    final all = [...history(order), TechStatusChange(status: to, at: at, note: note)];
    return order.copyWith(
      status: to,
      statusHistory: all.length > maxHistory ? all.sublist(all.length - maxHistory) : all,
      lastStatusChangeAt: at,
    );
  }

  static TechWorkOrder withPrice(TechWorkOrder order, Money price) {
    final after = order.copyWith(
      finalPriceCents: price,
      laborCents: price - order.partsClientCents - (order.shippingClientCents ?? Money.zero),
    );
    return after.copyWith(payment: _payment(after));
  }

  /// `tech-pricing.json`, paymentStatus.
  static TechPaymentState _payment(TechWorkOrder order) {
    final paid = order.payment.paidCents;
    final price = order.finalPriceCents;
    return order.payment.copyWith(
      status: order.status == WoStatus.closed
          ? (paid.isZero ? TechPaymentStatus.settled : TechPaymentStatus.depositToRefund)
          : price != null && paid.cents >= price.cents
          ? TechPaymentStatus.paid
          : paid.isZero
          ? TechPaymentStatus.unpaid
          : TechPaymentStatus.partial,
    );
  }

  /// Counted from [on], when there is one.
  static TechRepairWarranty startWarranty(TechRepairWarranty warranty, LisbonDate on) =>
      _until(warranty, warranty.enabled ? on.addDays(warranty.days) : null);

  static TechRepairWarranty _until(TechRepairWarranty warranty, LisbonDate? until) => warranty.copyWith(until: until);

  static bool isCovered(TechWorkOrder order, LisbonDate today) {
    final until = order.repairWarranty.until;
    return until != null && !today.isAfter(until);
  }

  /// "Possível garantia" (RF-TECH-05): the delivered work order of [deviceId] that still covers it.
  static T? possibleWarranty<T>(
    Iterable<T> orders,
    TechWorkOrder Function(T order) value,
    String deviceId,
    LisbonDate today,
  ) {
    T? found;
    for (final order in orders) {
      final v = value(order);
      if (v.deviceId != deviceId || v.status != WoStatus.delivered || !isCovered(v, today)) continue;
      if (found == null || v.repairWarranty.until!.isAfter(value(found).repairWarranty.until!)) found = order;
    }
    return found;
  }

  static LisbonDate dayOf(DateTime at) {
    final local = at.toLocal();
    return LisbonDate(local.year, local.month, local.day);
  }

  static int daysInState(TechWorkOrder order, LisbonDate today) => dayOf(order.lastStatusChangeAt).daysUntil(today);

  /// RF-TECH-53.
  static bool isStalled(TechWorkOrder order, LisbonDate today) =>
      isOpen(order.status) && order.status != WoStatus.ready && daysInState(order, today) >= stalledDays;

  /// RF-TECH-54.
  static bool isWaitingPickUp(TechWorkOrder order, LisbonDate today) =>
      order.status == WoStatus.ready && daysInState(order, today) >= readyDays;

  static bool isOpen(WoStatus status) => status != WoStatus.delivered && status != WoStatus.closed;

  static String number(TechWorkOrder order) => order.woNumber ?? order.provisionalNumber;

  /// "42" finds WO-0042, "joao" finds "João". [clientName] is the name today; the snapshot is the
  /// one at intake.
  static bool matches(TechWorkOrder order, String query, {String? clientName}) {
    final wanted = normalizeText(query);
    if (wanted.isEmpty) return true;
    final TechDeviceSnapshot(:brand, :model) = order.deviceSnapshot;
    final text = normalizeText(
      [number(order), order.provisionalNumber, clientName ?? order.clientSnapshot.name, ?brand, ?model].join(' '),
    );
    return wanted.split(' ').every(text.contains);
  }

  static String? _text(String? text) => (text ?? '').trim().isEmpty ? null : text!.trim();
}
