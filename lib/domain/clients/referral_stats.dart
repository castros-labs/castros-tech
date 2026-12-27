import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/doc.dart';

import '../payments/payment_rules.dart';

/// What the clients that [clientId] recommended brought. [profit] is only for the owner.
typedef Referrer = ({String clientId, int clients, int delivered, Money revenue, Money profit});

typedef ReferralSummary = ({int newClients, int recommended, Referrer? top});

/// Recommendations (RF-TECH-89; docs/04-domain/clients-devices-gdpr.md, `tech-referrals.json`): only
/// the direct ones, without chains.
abstract final class ReferralStats {
  /// The one that recommended more clients first, and then the one that brought more money.
  static List<Referrer> ranking(Iterable<Doc<TechClient>> clients, Iterable<Doc<TechWorkOrder>> orders) {
    final referrerOf = {for (final client in clients) client.id: ?client.value.referral.answer.referredByClientId};
    final found = <String, Referrer>{};
    for (final id in referrerOf.values) {
      final Referrer row =
          found[id] ?? (clientId: id, clients: 0, delivered: 0, revenue: Money.zero, profit: Money.zero);
      found[id] = (
        clientId: id,
        clients: row.clients + 1,
        delivered: row.delivered,
        revenue: row.revenue,
        profit: row.profit,
      );
    }
    for (final TechWorkOrder order in orders.map((order) => order.value)) {
      final row = found[referrerOf[order.clientId]];
      // Back in warranty, it was still delivered.
      if (row == null || order.deliveredOn == null || order.status == TechWorkOrderStatus.closed) continue;
      found[row.clientId] = (
        clientId: row.clientId,
        clients: row.clients,
        delivered: row.delivered + 1,
        revenue: row.revenue + (order.finalPriceCents ?? Money.zero),
        profit: row.profit + (PaymentRules.profit(order) ?? Money.zero),
      );
    }
    return [...found.values]..sort(
      (a, b) => switch (b.clients.compareTo(a.clients)) {
        0 => switch (b.revenue.compareTo(a.revenue)) {
          0 => a.clientId.compareTo(b.clientId),
          final byRevenue => byRevenue,
        },
        final byClients => byClients,
      },
    );
  }

  /// Clients by where they came from, the most common first.
  static Map<TechReferralSource, int> bySource(Iterable<Doc<TechClient>> clients) {
    final found = <TechReferralSource, int>{};
    for (final client in clients) {
      found.update(client.value.referral.answer.source, (count) => count + 1, ifAbsent: () => 1);
    }
    return Map.fromEntries(
      found.entries.toList()
        ..sort((a, b) => a.value == b.value ? a.key.index.compareTo(b.key.index) : b.value.compareTo(a.value)),
    );
  }

  /// "Boca a boca", in basis points of the clients with a known source. Null without any.
  static int? wordOfMouthShare(Map<TechReferralSource, int> bySource) {
    final known = bySource.entries
        .where((entry) => entry.key != TechReferralSource.unknown)
        .fold(0, (sum, entry) => sum + entry.value);
    return known == 0 ? null : Money(_wordOfMouth(bySource) * 10000).ratio(1, known).cents;
  }

  /// The clients created this month, and who recommended more of the ones of this year.
  static ReferralSummary summary(
    Iterable<Doc<TechClient>> clients,
    Iterable<Doc<TechWorkOrder>> orders, {
    required LisbonDate today,
    required LisbonDate Function(Doc<TechClient> client) createdOn,
  }) {
    final month = clients.where((client) => createdOn(client).yearMonth == today.yearMonth);
    final year = clients.where((client) => createdOn(client).year == today.year);
    return (
      newClients: month.length,
      recommended: _wordOfMouth(bySource(month)),
      top: ranking(year, orders).firstOrNull,
    );
  }

  static int _wordOfMouth(Map<TechReferralSource, int> bySource) =>
      (bySource[TechReferralSource.client] ?? 0) + (bySource[TechReferralSource.person] ?? 0);
}
