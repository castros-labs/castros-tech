import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/doc.dart';

import '../claims/claim_rules.dart';
import '../overhead/overhead_rules.dart';
import '../parts/closure_rules.dart';
import '../payments/payment_rules.dart';
import 'period.dart';

enum ProfitEntryKind { delivered, warranty, cancelled, claim }

/// What a work order, or the [claim] of one, adds to the profit of a period. A cost is negative.
typedef ProfitEntry = ({
  Doc<TechWorkOrder>? order,
  Doc<TechClaim>? claim,
  ProfitEntryKind kind,
  LisbonDate on,
  Money amount,
});

/// Profit of a month or of a year (RF-TECH-29, 30, 51, 52; docs/04-domain/pricing-payments-profit.md,
/// `tech-profit.json`). Worked out each time from the work orders: no totals are stored, so none can be
/// left behind. Only for the owner.
final class Profit {
  const Profit._({
    required this.revenue,
    required this.parts,
    required this.shipping,
    required this.warranty,
    required this.closedLoss,
    required this.overhead,
    required this.byCategory,
    required this.undecidedCount,
    required this.entries,
  });

  factory Profit.of(
    Iterable<Doc<TechWorkOrder>> orders,
    Iterable<TechOverheadExpense> expenses,
    Iterable<Doc<TechClaim>> claims,
    Period period,
  ) {
    var (revenue, parts, shipping) = (Money.zero, Money.zero, Money.zero);
    var (warranty, closedLoss, undecided) = (Money.zero, Money.zero, 0);
    final byCategory = <DeviceCategory, int>{};
    final entries = <ProfitEntry>[];
    for (final order in orders) {
      final value = order.value;
      final cost = PaymentRules.cost(value);
      if (value.closure case TechClosure(:final closedOn) when value.status == TechWorkOrderStatus.closed) {
        if (!period.contains(closedOn)) continue;
        closedLoss += cost.total;
        if (ClosureRules.needsDecision(value)) undecided++;
        entries.add((order: order, claim: null, kind: ProfitEntryKind.cancelled, on: closedOn, amount: -cost.total));
        continue;
      }
      final deliveredOn = value.deliveredOn;
      if (deliveredOn == null) continue;
      final rework = reworkCost(value);
      if (period.contains(deliveredOn)) {
        final price = value.finalPriceCents ?? Money.zero;
        final quoted = cost.parts - (value.warrantyCost?.partsCents ?? Money.zero);
        final sent =
            cost.shipping -
            (value.warrantyCost?.shippingCents ?? Money.zero) +
            // Of a work order that was cancelled and then reopened.
            cost.returnShipping -
            cost.refunds;
        revenue += price;
        parts += quoted;
        shipping += sent;
        byCategory.update(value.deviceSnapshot.category, (count) => count + 1, ifAbsent: () => 1);
        entries.add((
          order: order,
          claim: null,
          kind: ProfitEntryKind.delivered,
          on: deliveredOn,
          amount: price - quoted - sent,
        ));
      }
      if (reworkDay(value) case final day? when !rework.isZero && period.contains(day)) {
        warranty += rework;
        entries.add((order: order, claim: null, kind: ProfitEntryKind.warranty, on: day, amount: -rework));
      }
    }
    for (final claim in claims) {
      for (final (:on, :amount) in ClaimRules.costs(claim.value)) {
        if (!period.contains(on)) continue;
        warranty += amount;
        entries.add((
          order: orders.where((order) => order.id == claim.value.woId).firstOrNull,
          claim: claim,
          kind: ProfitEntryKind.claim,
          on: on,
          amount: -amount,
        ));
      }
    }
    final spent = OverheadRules.totals(expenses, period);
    return Profit._(
      revenue: revenue,
      parts: parts,
      shipping: shipping,
      warranty: warranty,
      closedLoss: closedLoss,
      overhead: spent.consumables + spent.tools,
      byCategory: byCategory,
      undecidedCount: undecided,
      entries: entries..sort((a, b) => b.on.compareTo(a.on)),
    );
  }

  final Money revenue;

  /// Without the ones of returns in warranty, which are in [warranty].
  final Money parts;

  /// With what was sent back to the suppliers, less their refunds: it can be below zero.
  final Money shipping;

  /// Returns in warranty, and the claims to the suppliers: below zero when they gave back more.
  final Money warranty;
  final Money closedLoss;
  final Money overhead;
  final Map<DeviceCategory, int> byCategory;

  /// Cancelled ones with parts that may still be kept or sent back: [closedLoss] can change.
  final int undecidedCount;

  /// The newest first.
  final List<ProfitEntry> entries;

  int get deliveredCount => byCategory.values.fold(0, (sum, count) => sum + count);
  int get closedCount => entries.where((entry) => entry.kind == ProfitEntryKind.cancelled).length;

  Money get _margin => revenue - parts - shipping - warranty;
  Money get total => _margin - closedLoss - overhead;

  /// Of each delivered work order, without the cancelled ones, the consumables and the tools. Null when
  /// nothing was delivered.
  Money? get average => deliveredCount == 0 ? null : _margin.ratio(1, deliveredCount);

  bool get isEmpty => entries.isEmpty && overhead.isZero;

  static Money reworkCost(TechWorkOrder order) => switch (order.warrantyCost) {
    TechWarrantyCost(:final partsCents, :final shippingCents) => partsCents + shippingCents,
    null => Money.zero,
  };

  /// When the costs of a return in warranty count: at the last delivery. Null while the first return
  /// was not delivered yet.
  static LisbonDate? reworkDay(TechWorkOrder order) =>
      order.redeliveredOn ?? (order.status == TechWorkOrderStatus.delivered ? order.deliveredOn : null);
}
