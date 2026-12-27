import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/doc.dart';

import '../parts/part_rules.dart';
import '../payments/payment_rules.dart';
import '../price_book/price_book_rules.dart';
import '../refusal.dart';
import '../stock/stock_rules.dart';
import 'work_order_rules.dart';

enum QuoteIssue { notAllowed, needsReason }

/// From the quote to the parts of the work order (docs/04-domain/wo-lifecycle.md, `quotes` of
/// `tech-work-orders.json`).
abstract final class QuoteRules {
  static const _canIssue = {
    WoStatus.received,
    WoStatus.diagnosing,
    WoStatus.awaitingApproval,
    WoStatus.awaitingParts,
    WoStatus.awaitingRepair,
    WoStatus.repairing,
  };

  static const _putBack = 'Cliente recusou o novo orçamento: reposto o aprovado';

  static bool isApproved(TechWorkOrder order) => order.quote?.approvedOn != null;

  /// Sent and waiting for the client.
  static bool isPending(TechWorkOrder order) => order.quote != null && !isApproved(order);

  static bool canIssue(TechWorkOrder order) => order.deliveredOn == null && _canIssue.contains(order.status);

  /// Null when the quote can be sent.
  static QuoteIssue? checkIssue(TechWorkOrder order, {String? reason}) {
    if (!canIssue(order)) return QuoteIssue.notAllowed;
    return isApproved(order) && (reason ?? '').trim().isEmpty ? QuoteIssue.needsReason : null;
  }

  /// The work order with [quote] sent. The approved one, if any, waits behind it; its parts and price
  /// stay until the client answers.
  static TechWorkOrder issue(
    TechWorkOrder order,
    TechQuote quote,
    TechQuoteInternal internal, {
    String? reason,
    required DateTime at,
  }) {
    if (checkIssue(order, reason: reason) != null) throw const RefusedException(Refusal.statusChange);
    final before = order.quote;
    final wasApproved = isApproved(order);
    final after = order.copyWith(
      quote: quote,
      quoteInternal: internal,
      quoteDraft: null,
      previousQuote: wasApproved
          ? TechPreviousQuote(quote: before!, internal: order.quoteInternal!, status: order.status)
          : order.previousQuote,
    );
    if (order.status == WoStatus.awaitingApproval) return after;
    return WorkOrderRules.enter(
      after,
      WoStatus.awaitingApproval,
      at: at,
      note: wasApproved ? newQuoteNote(before!.totalCents, reason!) : null,
    );
  }

  /// Kept in the history: the total the client had accepted, and why it changed.
  static String newQuoteNote(Money approved, String reason) {
    final text = 'Novo orçamento (antes ${approved.cents ~/ 100} €): ${reason.trim()}';
    return text.length <= 200 ? text : text.substring(0, 200);
  }

  /// The client accepted: the lines become parts with the price frozen. Without [to], it waits for
  /// the parts still to buy, if any.
  static WorkOrderOutcome approve(
    TechWorkOrder order,
    Iterable<Doc<TechPart>> parts, {
    required LisbonDate on,
    required DateTime at,
    required Stock stock,
    WoStatus? to,
  }) {
    final (quote, internal) = (order.quote, order.quoteInternal);
    if (!isPending(order) || internal == null) throw const RefusedException(Refusal.statusChange);
    final stored = {
      for (final part in parts)
        if (!PartRules.isExtra(part.value)) part.id: part.value,
    };
    final edits = <PartEdit>[
      for (final (index, line) in internal.input.lines.indexed)
        if (stored.remove(line.id) case final before)
          (
            id: line.id,
            before: before,
            after: _part(order, line, quote!.lines[index].clientUnitCents, before, on: on, stock: stock),
          ),
      ..._leaveOut(stored, at, stock),
    ];
    final after = order.copyWith(
      quote: quote!.copyWith(approvedOn: on),
      previousQuote: null,
      finalPriceCents: quote.totalCents,
      laborCents: quote.laborCents,
      shippingClientCents: quote.shippingCents,
      partsClientCents: Money.sum(quote.lines.map((line) => line.clientUnitCents * line.quantity)),
    );
    final all = PartRules.merged(parts, edits);
    return (
      order: WorkOrderRules.enter(
        PartRules.withOpenOrders(PartRules.withCosts(PaymentRules.withSummary(after), all), edits),
        to ?? (all.any(PartRules.isAwaited) ? WoStatus.awaitingParts : WoStatus.awaitingRepair),
        at: at,
      ),
      parts: _changed(edits),
      stock: stock.writes,
    );
  }

  /// One step back to "Aguarda Aprovação": the parts still to buy go, the ones from the stock go back to
  /// it, and the others stay as a cost.
  /// [order] is already in that state.
  static WorkOrderOutcome takeBackApproval(
    TechWorkOrder order,
    Iterable<Doc<TechPart>> parts, {
    required DateTime at,
    required Stock stock,
  }) {
    final quote = order.quote;
    if (quote == null || quote.approvedOn == null) return (order: order, parts: const [], stock: const []);
    final edits = _leaveOut(
      {
        for (final part in parts)
          if (!PartRules.isExtra(part.value)) part.id: part.value,
      },
      at,
      stock,
    );
    final after = order.copyWith(
      quote: quote.copyWith(approvedOn: null),
      finalPriceCents: null,
      laborCents: null,
      shippingClientCents: null,
      partsClientCents: Money.zero,
    );
    return (
      order: PartRules.withCosts(PaymentRules.withSummary(after), PartRules.merged(parts, edits)),
      parts: _changed(edits),
      stock: stock.writes,
    );
  }

  /// The client refused the new quote: back to the approved one, whose parts never left.
  static TechWorkOrder putBack(TechWorkOrder order, {required DateTime at}) {
    final previous = order.previousQuote;
    if (previous == null || order.status != WoStatus.awaitingApproval) {
      throw const RefusedException(Refusal.statusChange);
    }
    return WorkOrderRules.enter(
      order.copyWith(quote: previous.quote, quoteInternal: previous.internal, quoteDraft: null, previousQuote: null),
      previous.status,
      at: at,
      note: _putBack,
    );
  }

  /// The part of [line]. One that is not just to buy keeps its order and its state, and what it
  /// really cost.
  static TechPart _part(
    TechWorkOrder order,
    TechQuoteLineInput line,
    Money clientUnit,
    TechPart? before, {
    required LisbonDate on,
    required Stock stock,
  }) {
    var kept = before?.deletedAt == null ? before : null;
    final stockItemId = kept != null && PartRules.isBought(kept) ? null : line.stockItemId;
    if (kept != null && PartRules.isFromStock(kept)) {
      // The same units stay where they are.
      if (kept.stockItemId != stockItemId || kept.quantity != line.quantity) {
        kept = PartRules.notFromStock(stock.putBack(line.id, kept)).copyWith(state: TechPartState.planned);
      }
    }
    final isBought = kept != null && PartRules.isBought(kept);
    // Buying more of it is another line: this purchase is what it is.
    if (isBought && kept.quantity != line.quantity) throw const RefusedException(Refusal.orderedQuantity);
    final priceBookId = PriceBookRules.entryId(
      PriceBookRules.partKey(order.deviceSnapshot.category, line.model, line.partType, line.description),
    );
    final isHere = line.isInHand && !isBought || kept != null && PartRules.isHere(kept);
    final part =
        kept ??
        TechPart(
          source: TechPartSource.purchase,
          state: TechPartState.planned,
          bridgeEventId: before?.bridgeEventId,
          stockMovementId: before?.stockMovementId,
          priceBookId: priceBookId,
          partType: line.partType,
          description: line.description,
          model: line.model,
          quantity: line.quantity,
          unitCostCents: line.unitCostCents,
          margin: line.margin,
          clientUnitCents: clientUnit,
          isGift: line.isGift,
          schemaVersion: 1,
        );
    final isTaken = PartRules.isFromStock(part);
    final after = part.copyWith(
      state: isHere && part.state == TechPartState.planned ? TechPartState.received : part.state,
      receivedOn: isHere ? part.receivedOn ?? on : null,
      priceBookId: priceBookId,
      partType: line.partType,
      description: line.description,
      model: line.model,
      quantity: line.quantity,
      unitCostCents: isBought || isTaken ? part.unitCostCents : line.unitCostCents,
      margin: line.margin,
      clientUnitCents: clientUnit,
      isGift: line.isGift,
      giftHostPartId: line.giftHostId,
      isDropped: null,
    );
    return stockItemId == null || isTaken ? after : stock.take(line.id, after, stockItemId);
  }

  static List<PartEdit> _leaveOut(Map<String, TechPart> parts, DateTime at, Stock stock) => [
    for (final MapEntry(key: id, value: part) in parts.entries)
      if (part.deletedAt == null)
        (
          id: id,
          before: part,
          after: PartRules.isFromStock(part) && !stock.claimed.contains(id)
              ? stock.putBack(id, part).copyWith(deletedAt: at)
              : part.state == TechPartState.planned
              ? part.copyWith(deletedAt: at)
              : part.copyWith(isDropped: true, clientUnitCents: Money.zero),
        ),
  ];

  static List<PartEdit> _changed(List<PartEdit> edits) => [
    for (final edit in edits)
      if (edit.before != edit.after) edit,
  ];
}
