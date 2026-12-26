import 'package:castros_contracts/castros_contracts.dart';

enum PriceBookFilter { withoutReference, stale, aboveCompetitor }

/// Identity of a part and age of its prices (docs/04-domain/price-references.md).
abstract final class PriceBookRules {
  static String partKey(DeviceCategory category, String model, TechPartType type, String description) => [
    normalizeText(category.wire),
    normalizeText(model),
    // A film and an adhesive are both accessories.
    if (type case TechPartType.other || TechPartType.accessory) normalizeText(description) else type.wire,
  ].join('|');

  /// The same on every phone, so the same part is never written twice.
  static String entryId(String partKey) => partKey.replaceAll('/', '-');

  /// A shop already includes the adhesive and the screws in its service.
  static bool isComparable(TechPartType type) => type != TechPartType.accessory;

  static bool isStale(TechShopPrice price, LisbonDate today, TechPricing pricing) =>
      price.observedOn.daysUntil(today) > pricing.referenceStaleAfterDays;

  /// Shops whose price is missing or old.
  static List<TechReferenceShop> shopsToAsk(Map<String, TechShopPrice> prices, LisbonDate today, TechPricing pricing) =>
      [
        for (final shop in activeShops(pricing))
          if (prices[shop.id] case final price when price == null || isStale(price, today, pricing)) shop,
      ];

  static Iterable<TechReferenceShop> activeShops(TechPricing pricing) =>
      pricing.referenceShops.where((shop) => shop.active && shop.includesLabor);

  static bool passes(TechPriceBookEntry entry, PriceBookFilter filter, LisbonDate today, TechPricing pricing) {
    final prices = [for (final shop in activeShops(pricing)) entry.competitors?[shop.id]];
    return switch (filter) {
      PriceBookFilter.withoutReference => entry.comparable && prices.every((price) => price == null),
      PriceBookFilter.stale =>
        entry.comparable && prices.any((price) => price != null && isStale(price, today, pricing)),
      PriceBookFilter.aboveCompetitor => entry.lastStatus == TechComparisonStatus.aboveCompetitor,
    };
  }

  static bool matches(TechPriceBookEntry entry, String query) {
    final text = normalizeText('${entry.model} ${entry.description}');
    return normalizeText(query).split(' ').every(text.contains);
  }

  /// Parts already quoted for that model.
  static bool isOfModel(TechPriceBookEntry entry, DeviceCategory category, String model) =>
      entry.deviceCategory == category && normalizeText(entry.model) == normalizeText(model);
}
