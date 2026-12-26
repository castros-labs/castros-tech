import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/doc.dart';

import 'price_book_repository.dart';

/// Corrections made in "Preços de referência" (RF-TECH-68).
final class PriceBookActions {
  const PriceBookActions(this._repository, this._today);

  final PriceBookRepository _repository;
  final LisbonDate Function() _today;

  /// A null [price] takes it out. The same price typed again was seen again today.
  void setPrice(Doc<TechPriceBookEntry> entry, String shopId, Money? price) {
    final seen = price == null ? null : TechShopPrice(priceCents: price, observedOn: _today());
    _repository.write((
      id: entry.id,
      isNew: false,
      fields: const {},
      prices: {shopId: seen},
      quotedIn: null,
      observations: [if (seen != null) observation(shopId, seen)],
    ));
  }

  void setComparable(Doc<TechPriceBookEntry> entry, {required bool isComparable}) => _repository.write((
    id: entry.id,
    isNew: false,
    fields: {'comparable': isComparable},
    prices: const {},
    quotedIn: null,
    observations: const [],
  ));

  /// One a day for each shop: typed twice, it is the same one.
  static ({String id, TechPriceObservation value}) observation(String shopId, TechShopPrice price, {String? woId}) => (
    id: '$shopId-${price.observedOn}',
    value: TechPriceObservation(
      kind: TechObservationKind.competitor,
      shopId: shopId,
      priceCents: price.priceCents,
      observedOn: price.observedOn,
      woId: woId,
      schemaVersion: 1,
    ),
  );
}
