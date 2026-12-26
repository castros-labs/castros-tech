import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/doc.dart';

import '../payments/payment_rules.dart';
import '../price_book/price_book_rules.dart';
import '../refusal.dart';
import 'work_order_rules.dart';

/// A part before and after a change. [before] is null when it is new.
typedef PartEdit = ({String id, TechPart? before, TechPart after});

/// A work order and its parts after a change that touches both.
typedef QuoteOutcome = ({TechWorkOrder order, List<PartEdit> parts});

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

  static const allPartsHere = 'Todas as peças rececionadas';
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

  /// The parts still at the work order.
  static Iterable<Doc<TechPart>> current(Iterable<Doc<TechPart>> parts) =>
      parts.where((part) => part.value.deletedAt == null);

  static bool isMissing(TechPart part) => part.deletedAt == null && part.state == TechPartState.planned;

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
  static QuoteOutcome approve(
    TechWorkOrder order,
    Iterable<Doc<TechPart>> parts, {
    required LisbonDate on,
    required DateTime at,
    WoStatus? to,
  }) {
    final (quote, internal) = (order.quote, order.quoteInternal);
    if (!isPending(order) || internal == null) throw const RefusedException(Refusal.statusChange);
    final stored = {for (final part in parts) part.id: part.value};
    final edits = <PartEdit>[];
    var isWaiting = false;
    for (final (index, line) in internal.input.lines.indexed) {
      final before = stored.remove(line.id);
      final wasHere = before != null && before.deletedAt == null && before.state == TechPartState.received;
      final isHere = wasHere || line.isInHand;
      isWaiting |= !isHere;
      edits.add((
        id: line.id,
        before: before,
        after: _part(order, line, quote!.lines[index].clientUnitCents, on: isHere ? before?.receivedOn ?? on : null),
      ));
    }
    edits.addAll(_leaveOut(stored, at));
    final dropped = _droppedCost(edits);
    final shippingCost = internal.input.shippingCostCents;
    final after = order.copyWith(
      quote: quote!.copyWith(approvedOn: on),
      previousQuote: null,
      finalPriceCents: quote.totalCents,
      laborCents: quote.laborCents,
      shippingClientCents: quote.shippingCents,
      partsClientCents: Money.sum(quote.lines.map((line) => line.clientUnitCents * line.quantity)),
      partsCostCents: internal.partsCostCents + dropped,
      shippingCostCents: shippingCost,
    );
    return (
      order: WorkOrderRules.enter(
        PaymentRules.withSummary(after),
        to ?? (isWaiting ? WoStatus.awaitingParts : WoStatus.awaitingRepair),
        at: at,
      ),
      parts: _changed(edits),
    );
  }

  /// One step back to "Aguarda Aprovação": the parts that did not arrive go, the others stay as a
  /// cost. [order] is already in that state.
  static QuoteOutcome takeBackApproval(TechWorkOrder order, Iterable<Doc<TechPart>> parts, {required DateTime at}) {
    final quote = order.quote;
    if (quote == null || quote.approvedOn == null) return (order: order, parts: const []);
    final edits = _leaveOut({for (final part in parts) part.id: part.value}, at);
    return (
      order: PaymentRules.withSummary(
        order.copyWith(
          quote: quote.copyWith(approvedOn: null),
          finalPriceCents: null,
          laborCents: null,
          shippingClientCents: null,
          partsClientCents: Money.zero,
          partsCostCents: _droppedCost(edits),
          shippingCostCents: Money.zero,
        ),
      ),
      parts: _changed(edits),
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

  /// A part arrived, or did not after all. With the last one the repair can start.
  static QuoteOutcome receive(
    TechWorkOrder order,
    Iterable<Doc<TechPart>> parts,
    String id, {
    required bool isHere,
    required LisbonDate on,
    required DateTime at,
  }) {
    final part = current(parts).where((part) => part.id == id).firstOrNull?.value;
    if (part == null) throw const RefusedException(Refusal.workOrderChanged);
    final after = part.copyWith(
      state: isHere ? TechPartState.received : TechPartState.planned,
      receivedOn: isHere ? on : null,
    );
    final isWaiting = !isHere || current(parts).any((other) => other.id != id && isMissing(other.value));
    return (
      order: !isWaiting && order.status == WoStatus.awaitingParts
          ? WorkOrderRules.enter(order, WoStatus.awaitingRepair, at: at, note: allPartsHere)
          : order,
      parts: [(id: id, before: part, after: after)],
    );
  }

  static TechPart _part(TechWorkOrder order, TechQuoteLineInput line, Money clientUnit, {LisbonDate? on}) => TechPart(
    source: TechPartSource.purchase,
    state: on == null ? TechPartState.planned : TechPartState.received,
    receivedOn: on,
    priceBookId: PriceBookRules.entryId(
      PriceBookRules.partKey(order.deviceSnapshot.category, line.model, line.partType, line.description),
    ),
    partType: line.partType,
    description: line.description,
    model: line.model,
    quantity: line.quantity,
    unitCostCents: line.unitCostCents,
    margin: line.margin,
    clientUnitCents: clientUnit,
    isGift: line.isGift,
    giftHostPartId: line.giftHostId,
    schemaVersion: 1,
  );

  static List<PartEdit> _leaveOut(Map<String, TechPart> parts, DateTime at) => [
    for (final MapEntry(key: id, value: part) in parts.entries)
      if (part.deletedAt == null)
        (
          id: id,
          before: part,
          after: part.state == TechPartState.received
              ? part.copyWith(isDropped: true, clientUnitCents: Money.zero)
              : part.copyWith(deletedAt: at),
        ),
  ];

  static Money _droppedCost(List<PartEdit> edits) => Money.sum([
    for (final edit in edits)
      if (edit.after.isDropped ?? false) edit.after.unitCostCents * edit.after.quantity,
  ]);

  static List<PartEdit> _changed(List<PartEdit> edits) => [
    for (final edit in edits)
      if (edit.before != edit.after) edit,
  ];
}
