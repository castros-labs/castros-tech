import 'package:castros_contracts/castros_contracts.dart';

/// A line with its price. [baseUnit] is the cost the margin was applied to: null for a gift.
typedef PricedLine = ({TechQuoteLineInput input, Money? baseUnit, Money clientUnit});

/// A quote worked out from what the owner typed. Internal: what the client may see comes only from
/// [toQuote].
final class PricedQuote {
  const PricedQuote({
    required this.input,
    required this.lines,
    required this.shippingClient,
    required this.partsClient,
    required this.partsCost,
    required this.roundedTotal,
    required this.adjustments,
    required this.total,
    required this.comparison,
    required this.perShop,
    required this.warnings,
  });

  final TechQuoteInput input;
  final List<PricedLine> lines;
  final Money shippingClient;
  final Money partsClient;
  final Money partsCost;

  /// Null when the total was typed.
  final Money? roundedTotal;
  final List<TechQuoteAdjustment> adjustments;
  final Money total;

  /// Null without comparable parts.
  final TechQuoteComparison? comparison;

  /// What each shop charges for the same; null when it misses a price.
  final Map<String, Money?> perShop;
  final List<TechQuoteWarning> warnings;

  Money get labor => total - partsClient - shippingClient;
  Money get profit => total - partsCost - input.shippingCostCents;

  /// Client prices only (RF-TECH-66).
  TechQuote toQuote({required LisbonDate sentOn, required TechQuoteChannel channel}) => TechQuote(
    lines: [
      for (final (:input, baseUnit: _, :clientUnit) in lines)
        TechQuoteLine(
          partId: input.id,
          description: input.description,
          quantity: input.quantity,
          clientUnitCents: clientUnit,
          isGift: input.isGift,
        ),
    ],
    laborCents: labor,
    shippingCents: shippingClient,
    totalCents: total,
    sentOn: sentOn,
    channel: channel,
  );

  TechQuoteInternal toInternal() => TechQuoteInternal(
    input: input,
    mode: roundedTotal == null ? TechQuoteMode.manual : TechQuoteMode.auto,
    roundedTotalCents: roundedTotal,
    adjustments: adjustments,
    comparison: comparison,
    partsCostCents: partsCost,
    profitCents: profit,
    warnings: warnings,
  );
}

/// Quote prices (docs/04-domain/pricing-payments-profit.md, `tech-pricing.json`). Integer cents only.
final class Pricing {
  const Pricing(this.settings);

  final TechPricing settings;

  /// What applies until the owner changes something.
  static const defaults = TechPricing(
    brackets: [
      TechRateBracket(upToCents: 5000, rateBp: 1000),
      TechRateBracket(upToCents: 15000, rateBp: 600),
      TechRateBracket(upToCents: null, rateBp: 300),
    ],
    minMarginCents: Money(100),
    maxMarginCents: null,
    lineRoundingStepCents: Money(100),
    totalStepCents: Money(500),
    defaultLaborCents: Money(2000),
    competitorBrackets: [
      TechRateBracket(upToCents: 5000, rateBp: 8500),
      TechRateBracket(upToCents: 15000, rateBp: 8000),
      TechRateBracket(upToCents: 30000, rateBp: 7500),
      TechRateBracket(upToCents: null, rateBp: 7000),
    ],
    competitorCeilingGapBp: 1000,
    competitorStepCents: Money(500),
    minProfitCents: Money(2000),
    referenceShops: [
      TechReferenceShop(id: 'shopA', name: 'Loja A', includesLabor: true, active: true),
      TechReferenceShop(id: 'shopB', name: 'Loja B', includesLabor: true, active: true),
    ],
    referenceStaleAfterDays: 60,
    marginProfiles: [],
  );

  static const _bp = 10000;

  /// Each slice of [amount] at its own rate, so a bracket never makes a price jump.
  static Money _marginal(Money amount, List<TechRateBracket> brackets) {
    var (from, scaled) = (0, 0);
    for (final TechRateBracket(:upToCents, :rateBp) in brackets) {
      final to = upToCents == null || upToCents > amount.cents ? amount.cents : upToCents;
      if (to > from) scaled += (to - from) * rateBp;
      if (upToCents == null || upToCents >= amount.cents) break;
      from = upToCents;
    }
    return Money(scaled).ratio(1, _bp);
  }

  static Money _roundUp(Money amount, Money step) => Money((amount.cents + step.cents - 1) ~/ step.cents * step.cents);

  Money autoMargin(Money cost) {
    var margin = _marginal(cost, settings.brackets);
    if (margin < settings.minMarginCents) margin = settings.minMarginCents;
    final cap = settings.maxMarginCents;
    return cap != null && margin.cents > cap ? Money(cap) : margin;
  }

  Money clientUnit(Money cost, TechMargin margin) {
    final value = margin.value ?? 0;
    return switch (margin.mode) {
      TechMarginMode.price => Money(value),
      TechMarginMode.auto => _roundUp(cost + autoMargin(cost), settings.lineRoundingStepCents),
      TechMarginMode.percent => _roundUp(cost + cost.ratio(value, _bp), settings.lineRoundingStepCents),
      TechMarginMode.amount => _roundUp(cost + Money(value), settings.lineRoundingStepCents),
    };
  }

  Money target(Money reference) => _marginal(reference, settings.competitorBrackets);
  Money ceiling(Money reference) => target(reference) + reference.ratio(settings.competitorCeilingGapBp, _bp);

  bool isWholeEuros(Money price) => price.cents % settings.lineRoundingStepCents.cents == 0;
  bool isValidTotal(Money total) => total.cents % settings.totalStepCents.cents == 0;

  /// The line that carries the cost of [gift]: the one chosen, or the dearest.
  static TechQuoteLineInput? hostOf(TechQuoteLineInput gift, List<TechQuoteLineInput> lines) {
    TechQuoteLineInput? dearest;
    for (final line in lines) {
      if (line.isGift) continue;
      if (line.id == gift.giftHostId) return line;
      if (dearest == null || line.unitCostCents > dearest.unitCostCents) dearest = line;
    }
    return dearest;
  }

  PricedQuote price(TechQuoteInput input) {
    final hosted = <String, Money>{};
    for (final gift in input.lines.where((line) => line.isGift)) {
      if (hostOf(gift, input.lines) case final host?) {
        hosted[host.id] = (hosted[host.id] ?? Money.zero) + gift.unitCostCents * gift.quantity;
      }
    }
    final lines = <PricedLine>[
      for (final line in input.lines)
        if (line.isGift)
          (input: line, baseUnit: null, clientUnit: Money.zero)
        else
          _priced(line, line.unitCostCents + (hosted[line.id] ?? Money.zero).ratio(1, line.quantity)),
    ];
    final partsClient = Money.sum(lines.map((line) => line.clientUnit * line.input.quantity));
    final partsCost = Money.sum(input.lines.map((line) => line.unitCostCents * line.quantity));
    final shippingClient = _roundUp(input.shippingCostCents, settings.lineRoundingStepCents);
    Money profitAt(Money total) => total - partsCost - input.shippingCostCents;

    final comparable = [...input.lines.where((line) => line.comparable && !line.isGift)];
    final perShop = comparable.isEmpty
        ? const <String, Money?>{}
        : {
            for (final shop in settings.referenceShops)
              if (shop.active && shop.includesLabor) shop.id: _shopTotal(shop.id, comparable),
          };
    final (:shop, total: reference) = _cheapest(perShop);

    final typed = input.totalCents;
    final adjustments = <TechQuoteAdjustment>[];
    Money? rounded;
    final Money total;
    if (typed != null) {
      total = typed;
    } else {
      final labor = input.laborCents ?? settings.defaultLaborCents;
      rounded = _roundUp(partsClient + shippingClient + labor, settings.totalStepCents);
      adjustments.add(TechQuoteAdjustment(step: TechQuoteStep.roundUpTo5, totalCents: rounded));
      total = reference == null ? rounded : _adjust(rounded, reference, profitAt, adjustments);
    }

    final comparison = comparable.isEmpty ? null : _compare(total, shop, reference);
    return PricedQuote(
      input: input,
      lines: lines,
      shippingClient: shippingClient,
      partsClient: partsClient,
      partsCost: partsCost,
      roundedTotal: rounded,
      adjustments: adjustments,
      total: total,
      comparison: comparison,
      perShop: perShop,
      warnings: [
        if (profitAt(total) < settings.minProfitCents) TechQuoteWarning.belowMinProfit,
        if ((total - partsClient - shippingClient).isNegative) TechQuoteWarning.negativeLabor,
        if (comparison?.status == TechComparisonStatus.aboveCompetitor) TechQuoteWarning.aboveCompetitor,
        if (comparison?.status == TechComparisonStatus.incomplete) TechQuoteWarning.referenceMissing,
      ],
    );
  }

  PricedLine _priced(TechQuoteLineInput line, Money base) =>
      (input: line, baseUnit: base, clientUnit: clientUnit(base, line.margin));

  static Money? _shopTotal(String shop, List<TechQuoteLineInput> lines) {
    var total = Money.zero;
    for (final line in lines) {
      final price = line.competitors[shop];
      if (price == null) return null;
      total += price.priceCents * line.quantity;
    }
    return total;
  }

  static ({String? shop, Money? total}) _cheapest(Map<String, Money?> perShop) {
    String? shop;
    Money? best;
    for (final MapEntry(:key, :value) in perShop.entries) {
      if (value == null || (best != null && value >= best)) continue;
      (shop, best) = (key, value);
    }
    return (shop: shop, total: best);
  }

  /// Up to the target without passing the ceiling, or one step down without losing the least profit.
  Money _adjust(
    Money rounded,
    Money reference,
    Money Function(Money total) profitAt,
    List<TechQuoteAdjustment> adjustments,
  ) {
    void add(TechQuoteStep step, Money total, TechQuoteStepReason reason) =>
        adjustments.add(TechQuoteAdjustment(step: step, totalCents: total, reason: reason));
    final (target, ceiling, step) = (this.target(reference), this.ceiling(reference), settings.competitorStepCents);
    var total = rounded;
    if (total > ceiling) {
      if (profitAt(total - step) < settings.minProfitCents) {
        add(TechQuoteStep.keep, total, TechQuoteStepReason.minProfitFloor);
      } else {
        total -= step;
        add(TechQuoteStep.minus5, total, TechQuoteStepReason.aboveTarget);
      }
      return total;
    }
    if (total >= target) {
      add(TechQuoteStep.keep, total, TechQuoteStepReason.betweenTargetAndCeiling);
      return total;
    }
    while (total < target) {
      if (total + step > ceiling) {
        add(TechQuoteStep.stop, total, TechQuoteStepReason.plus5WouldExceedCeiling);
        break;
      }
      total += step;
      add(TechQuoteStep.plus5, total, TechQuoteStepReason.belowTarget);
    }
    return total;
  }

  TechQuoteComparison _compare(Money total, String? shop, Money? reference) {
    if (reference == null) return const TechQuoteComparison(status: TechComparisonStatus.incomplete);
    return TechQuoteComparison(
      status: total <= ceiling(reference)
          ? TechComparisonStatus.competitive
          : total <= reference
          ? TechComparisonStatus.close
          : TechComparisonStatus.aboveCompetitor,
      cheapestShopId: shop,
      competitorTotalCents: reference,
      targetCents: target(reference),
      ceilingCents: ceiling(reference),
      ratioBp: Money(total.cents * _bp).ratio(1, reference.cents).cents,
    );
  }
}
