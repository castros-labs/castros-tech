import 'dart:math';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/doc.dart';

import '../bridge/bridge_rules.dart';
import '../payments/payment_rules.dart';
import '../refusal.dart';
import '../stock/stock_rules.dart';
import '../workorders/work_order_rules.dart';
import 'part_rules.dart';

/// Parts to send back together, as the owner typed it. Empty text is "not given".
typedef ReturnDraft = ({
  String? supplierId,
  String? supplierName,
  List<String> partIds,
  LisbonDate sentOn,
  String tracking,
  Money shipping,

  /// Null: already paid, castros-finance is not told.
  String? fundingKey,

  /// What the supplier should give back.
  Money refund,
});

/// What happens to the bought parts of a cancelled work order. The ones in neither wait.
typedef Destinations = ({Set<String> keep, List<ReturnDraft> returns});

/// Parts of a cancelled work order (RF-TECH-13, 70, 71; docs/04-domain/parts-and-stock.md,
/// `tech-cancelled-parts.json`).
abstract final class ClosureRules {
  static const later = (keep: <String>{}, returns: <ReturnDraft>[]);

  /// Something was bought and its destination is still to choose. One that was cancelled before this
  /// was asked counts while it has costs.
  static bool needsDecision(TechWorkOrder order) => switch (order.closure) {
    null => false,
    TechClosure(undecidedParts: final parts?) => parts > 0,
    _ => !(order.partsCostCents + order.shippingCostCents).isZero,
  };

  static bool awaitsRefund(TechWorkOrder order) =>
      (order.returnShipments ?? const {}).values.any((shipment) => shipment.refund == TechRefundState.expected);

  /// Part it belongs to → its number and shipment.
  static MapEntry<String, TechReturnShipment>? shipmentOf(TechWorkOrder order, String partId) =>
      (order.returnShipments ?? const <String, TechReturnShipment>{}).entries
          .where((entry) => entry.value.partIds.contains(partId))
          .firstOrNull;

  /// [order] was just cancelled, or was before: what came from the stock goes back by itself, and the
  /// bought parts go where the owner says: some to [keep], others in new [shipments].
  static WorkOrderOutcome settle(
    TechWorkOrder order,
    Iterable<Doc<TechPart>> parts, {
    required Stock stock,
    Set<String> keep = const {},
    Map<String, TechReturnShipment> shipments = const {},
  }) {
    if (order.status != WoStatus.closed) throw const RefusedException(Refusal.workOrderChanged);
    final sent = {for (final shipment in shipments.values) ...shipment.partIds};
    final edits = <PartEdit>[];
    for (final Doc(:id, value: part) in PartRules.current(parts)) {
      final isChosen = keep.contains(id) || sent.contains(id);
      if (isChosen && !PartRules.isUndecided(part)) throw const RefusedException(Refusal.workOrderChanged);
      final after = PartRules.isFromStock(part) && PartRules.isHere(part)
          ? stock.putBack(id, part)
          : keep.contains(id)
          ? PartRules.isHere(part)
                ? stock.keep(id, part, order.deviceSnapshot.category)
                : part.copyWith(keepOnArrival: true)
          : sent.contains(id)
          ? part.copyWith(state: TechPartState.returnedToSupplier)
          : part;
      if (after != part) edits.add((id: id, before: part, after: after));
    }
    return _outcome(
      shipments.isEmpty ? order : order.copyWith(returnShipments: {...?order.returnShipments, ...shipments}),
      parts,
      edits,
      stock,
    );
  }

  /// New ones, by the number that goes in the ids of their events.
  static Map<String, TechReturnShipment> shipments(
    String woId,
    List<ReturnDraft> drafts, {
    required DateTime at,
    required Random random,
  }) => {
    for (final (index, draft) in drafts.indexed)
      if (PaymentRules.newId(at.add(Duration(milliseconds: index)), random) case final number)
        number: TechReturnShipment(
          supplierId: draft.supplierId,
          supplierName: draft.supplierName,
          partIds: draft.partIds,
          sentOn: draft.sentOn,
          trackingNumber: _text(draft.tracking),
          shippingCents: draft.shipping,
          shippingFundingKey: draft.fundingKey,
          shippingEventId: BridgeRules.shippingEventId(woId, number),
          refund: TechRefundState.expected,
          refundCents: draft.refund,
          refundEventId: BridgeRules.refundEventId(woId, number),
        ),
  };

  /// [shipment] as it should have been. The money that already arrived stays.
  static TechReturnShipment corrected(TechReturnShipment shipment, ReturnDraft draft) => shipment.copyWith(
    sentOn: draft.sentOn,
    trackingNumber: _text(draft.tracking),
    shippingCents: draft.shipping,
    shippingFundingKey: draft.fundingKey,
    refundCents: shipment.refund == TechRefundState.expected ? draft.refund : shipment.refundCents,
  );

  /// Cost with the [parts] to choose sent back in [returns], before anything is written. The ones from
  /// the stock go back to it.
  static WorkOrderCost preview(TechWorkOrder order, Iterable<Doc<TechPart>> parts, List<ReturnDraft> returns) {
    final cost = PaymentRules.cost(
      PartRules.withCosts(order.copyWith(status: WoStatus.closed), [
        for (final part in PartRules.current(parts))
          if (!PartRules.isFromStock(part.value)) part.value,
      ]),
    );
    final shipping = Money.sum(returns.map((draft) => draft.shipping));
    final refunds = Money.sum(returns.map((draft) => draft.refund));
    return (
      parts: cost.parts,
      shipping: cost.shipping,
      returnShipping: cost.returnShipping + shipping,
      refunds: cost.refunds + refunds,
      total: cost.total + shipping - refunds,
    );
  }

  /// Parts that a reopened work order does not get back.
  static List<TechPart> gone(Iterable<Doc<TechPart>> parts, {required Stock stock}) => [
    for (final Doc(value: part) in PartRules.current(parts))
      if (part.state == TechPartState.returnedToSupplier ||
          part.state == TechPartState.keptInInventory && !stock.canTakeBack(part))
        part,
  ];

  /// What the work order had comes back to it, as far as it still can: a kept part that was already
  /// used elsewhere stays a cost, and so does one that was sent back.
  static WorkOrderOutcome reopen(TechWorkOrder order, Iterable<Doc<TechPart>> parts, {required Stock stock}) =>
      _outcome(order, parts, [
        for (final Doc(:id, value: part) in PartRules.current(parts))
          if (switch (part.state) {
                TechPartState.backToStock => stock.take(id, part, part.stockItemId!),
                TechPartState.keptInInventory when stock.canTakeBack(part) => stock.takeBack(id, part),
                TechPartState.ordered when part.keepOnArrival ?? false => part.copyWith(keepOnArrival: null),
                _ => null,
              }
              case final after?)
            (id: id, before: part, after: after),
      ], stock);

  /// A kept part waits for a decision again.
  static WorkOrderOutcome undecide(
    TechWorkOrder order,
    Iterable<Doc<TechPart>> parts,
    String id, {
    required Stock stock,
  }) {
    final part = PartRules.current(parts).where((part) => part.id == id).firstOrNull?.value;
    if (part == null) throw const RefusedException(Refusal.workOrderChanged);
    final after = part.state == TechPartState.keptInInventory
        ? stock.takeBack(id, part)
        : part.keepOnArrival ?? false
        ? part.copyWith(keepOnArrival: null)
        : throw const RefusedException(Refusal.workOrderChanged);
    return _outcome(order, parts, [(id: id, before: part, after: after)], stock);
  }

  /// The shipment never was: its parts are here again.
  static WorkOrderOutcome annulShipment(TechWorkOrder order, Iterable<Doc<TechPart>> parts, String number) {
    final shipment = order.returnShipments?[number];
    if (shipment == null || shipment.refund == TechRefundState.received) {
      throw const RefusedException(Refusal.workOrderChanged);
    }
    return _outcome(order.copyWith(returnShipments: {...order.returnShipments!}..remove(number)), parts, [
      for (final Doc(:id, value: part) in PartRules.current(parts))
        if (shipment.partIds.contains(id) && part.state == TechPartState.returnedToSupplier)
          (id: id, before: part, after: part.copyWith(state: _beforeReturn(part))),
    ], null);
  }

  static TechPartState _beforeReturn(TechPart part) =>
      part.receivedOn == null ? TechPartState.ordered : TechPartState.received;

  static String? _text(String text) => text.trim().isEmpty ? null : text.trim();

  static WorkOrderOutcome _outcome(
    TechWorkOrder order,
    Iterable<Doc<TechPart>> parts,
    List<PartEdit> edits,
    Stock? stock,
  ) => (
    order: PaymentRules.withSummary(PartRules.settled(order, PartRules.merged(parts, edits), edits)),
    parts: edits,
    stock: stock?.writes ?? const [],
  );
}
