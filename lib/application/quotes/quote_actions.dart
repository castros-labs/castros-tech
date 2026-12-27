import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/doc.dart';

import '../../domain/parts/part_rules.dart';
import '../../domain/price_book/price_book_rules.dart';
import '../../domain/pricing/pricing.dart';
import '../../domain/refusal.dart';
import '../../domain/stock/stock_rules.dart';
import '../../domain/workorders/quote_rules.dart';
import '../price_book/price_book_actions.dart';
import '../price_book/price_book_repository.dart';
import '../workorders/work_order_repository.dart';

/// Use cases of a quote and of the parts it creates (RF-TECH-12, 16, 68). A refused change throws
/// [RefusedException].
final class QuoteActions {
  const QuoteActions(this._repository, this._now, this._today);

  final WorkOrderRepository _repository;
  final DateTime Function() _now;
  final LisbonDate Function() _today;

  String newLineId() => _repository.newPartId();

  /// Null forgets it.
  void saveDraft(Doc<TechWorkOrder> order, TechQuoteInput? draft) {
    if (draft != order.value.quoteDraft) _repository.update(order, order.value.copyWith(quoteDraft: draft));
  }

  /// Writes the quote, the new state and what the price book learns, all together.
  WorkOrderOutcome send(
    Doc<TechWorkOrder> order,
    PricedQuote priced,
    TechQuoteChannel channel, {
    String? reason,
    required DocList<TechPriceBookEntry>? book,
  }) {
    final after = QuoteRules.issue(
      order.value,
      priced.toQuote(sentOn: _today(), channel: channel),
      priced.toInternal(),
      reason: reason,
      at: _now(),
    );
    return _write(order, (order: after, parts: const [], stock: const []), book: _learn(order, priced, book));
  }

  WorkOrderOutcome approve(
    Doc<TechWorkOrder> order,
    Iterable<Doc<TechPart>> parts, {
    required LisbonDate on,
    required DocList<TechStockItem>? items,
    Set<String> claimed = const {},
    TechWorkOrderStatus? to,
  }) {
    checkKnown(order.value, parts);
    final at = _now();
    final stock = Stock(items?.docs, at: at, on: _today(), woId: order.id, claimed: claimed);
    return _write(order, QuoteRules.approve(order.value, parts, on: on, at: at, stock: stock, to: to));
  }

  WorkOrderOutcome putBack(Doc<TechWorkOrder> order) =>
      _write(order, (order: QuoteRules.putBack(order.value, at: _now()), parts: const [], stock: const []));

  WorkOrderOutcome _write(Doc<TechWorkOrder> order, WorkOrderOutcome outcome, {List<PriceBookWrite> book = const []}) {
    final isNewState = outcome.order.lastStatusChangeAt != order.value.lastStatusChangeAt;
    _repository.update(
      order,
      outcome.order,
      history: isNewState ? (add: outcome.order.statusHistory.last, remove: null) : null,
      parts: outcome.parts,
      stock: outcome.stock,
      book: book,
    );
    return outcome;
  }

  /// Offline, the parts of an approved quote may not be on this phone. Without them the cost would be
  /// wrong.
  static void checkKnown(TechWorkOrder order, Iterable<Doc<TechPart>> parts) {
    final approved = QuoteRules.isApproved(order) ? order.quote : order.previousQuote?.quote;
    final known = {for (final part in parts) part.id};
    if (approved != null && approved.lines.any((line) => !known.contains(line.partId))) {
      throw const RefusedException(Refusal.needsConnection);
    }
  }

  List<PriceBookWrite> _learn(Doc<TechWorkOrder> order, PricedQuote priced, DocList<TechPriceBookEntry>? book) {
    final today = _today();
    final category = order.value.deviceSnapshot.category;
    return [
      for (final (:input, baseUnit: _, :clientUnit) in priced.lines)
        if (PriceBookRules.partKey(category, input.model, input.partType, input.description) case final key)
          if (PriceBookRules.entryId(key) case final id)
            if (book?.find(id)?.value.competitors ?? const <String, TechShopPrice>{} case final known)
              (
                id: id,
                isNew: book?.find(id) == null,
                fields: {
                  'partKey': key,
                  'deviceCategory': category.wire,
                  'model': input.model,
                  'partType': input.partType.wire,
                  'description': input.description,
                  'comparable': input.comparable,
                  'lastCostCents': input.unitCostCents.cents,
                  // A gift says nothing about the price of the part.
                  if (!input.isGift) ...{
                    'lastClientUnitCents': clientUnit.cents,
                    'lastMargin': input.margin.toJson(),
                    if (input.comparable) 'lastStatus': ?priced.comparison?.status.wire,
                  },
                  'lastQuotedOn': today.toString(),
                  'schemaVersion': 1,
                },
                prices: {
                  for (final MapEntry(key: shop, value: price) in input.competitors.entries)
                    if (known[shop] != price && !_isOlder(price, known[shop])) shop: price,
                },
                quotedIn: order.id,
                observations: [
                  (
                    id: 'cost-${order.id}-$today',
                    value: TechPriceObservation(
                      kind: TechObservationKind.cost,
                      priceCents: input.unitCostCents,
                      observedOn: today,
                      woId: order.id,
                      schemaVersion: 1,
                    ),
                  ),
                  for (final MapEntry(key: shop, value: price) in input.competitors.entries)
                    if (known[shop] != price && !_isOlder(price, known[shop]))
                      PriceBookActions.observation(shop, price, woId: order.id),
                ],
              ),
    ];
  }

  static bool _isOlder(TechShopPrice price, TechShopPrice? known) =>
      known != null && known.observedOn.isAfter(price.observedOn);
}
