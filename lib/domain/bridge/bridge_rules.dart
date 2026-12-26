import 'package:castros_contracts/castros_contracts.dart';

enum BridgeWriteKind { same, reversal, created }

/// An event of `bridge/main/events` to write.
typedef BridgeWrite = ({BridgeWriteKind kind, BridgeEvent event});

/// What tells castros-finance that personal money moved (RF-TECH-31, 33; `events` of
/// `tech-payments.json` and `tech-part-orders.json`). Built from the contract only, with ids that repeat when the write does.
abstract final class BridgeRules {
  static String paymentEventId(String woId, String paymentId) => 'wo-$woId-pay-$paymentId';

  /// Recording ([before] is null), correcting or annulling ([after] has `annulledAt`) a payment.
  /// [current] is the event of [before]. After Finance dealt with it, it is reversed and a correction
  /// goes on in the next event, which [after] has to carry: see [eventIdAfter].
  static List<BridgeWrite> payment({
    required String woId,
    required String woNumber,
    required String paymentId,
    required TechPayment after,
    TechPayment? before,
    BridgeEvent? current,
  }) {
    final isAnnulled = after.annulledAt != null;
    if (before != null && !isAnnulled && !movesMoney(before, after)) return const [];
    BridgeEvent event(String id) => BridgeEvent(
      eventId: id,
      kind: BridgeEventKind.woPayment,
      direction: _direction(after),
      amountCents: after.amountCents,
      occurredOn: after.receivedOn,
      fundingKey: after.fundingKey,
      // Never a name or anything else of the client.
      description: '$woNumber · ${after.kind == TechPaymentKind.refund ? 'reembolso' : 'pagamento'}',
      reference: BridgeEventReference(woId: woId, woNumber: woNumber, paymentId: paymentId),
      status: BridgeEventStatus.pending,
    );
    return _write(woNumber, current: before == null ? null : current!, next: isAnnulled ? null : event(after.eventId));
  }

  /// Buying, correcting or cancelling (in [after] nothing is bought) a part. [current] is the event
  /// of [before]. [after] already carries the id of its event: see [partEventId].
  static List<BridgeWrite> purchase({
    required String woId,
    required String woNumber,
    required String partId,
    required TechPart before,
    required TechPart after,
    BridgeEvent? current,
  }) {
    if (!movesPurchase(before, after)) return const [];
    return _write(
      woNumber,
      current: isTold(before) ? current! : null,
      next: !isTold(after)
          ? null
          : BridgeEvent(
              eventId: after.bridgeEventId!,
              kind: BridgeEventKind.partPurchase,
              direction: BridgeEventDirection.moneyOut,
              amountCents: purchaseAmount(after),
              occurredOn: after.orderedOn!,
              fundingKey: after.fundingKey!,
              description: '$woNumber · peça',
              reference: BridgeEventReference(woId: woId, woNumber: woNumber, partId: partId),
              status: BridgeEventStatus.pending,
            ),
    );
  }

  static Money purchaseAmount(TechPart part) => part.unitCostCents * part.quantity + (part.shippingCents ?? Money.zero);

  /// Finance only knows about a purchase that cost something and was not already paid.
  static bool isTold(TechPart part) =>
      part.orderedOn != null && part.fundingKey != null && purchaseAmount(part).isPositive;

  static bool movesPurchase(TechPart before, TechPart after) =>
      isTold(before) != isTold(after) ||
      isTold(after) &&
          (purchaseAmount(before) != purchaseAmount(after) ||
              before.orderedOn != after.orderedOn ||
              before.fundingKey != after.fundingKey);

  /// The event after [last], which the part already used: `part-{id}`, `part-{id}n2`, `part-{id}n3`…
  static String partEventId(String partId, {String? last}) {
    final first = 'part-$partId';
    if (last == null) return first;
    final rest = last.substring(first.length);
    return '${first}n${rest.isEmpty ? 2 : int.parse(rest.substring(1)) + 1}';
  }

  /// From [current] to [next]. Null is no money: before the first one, or once it does not count.
  static List<BridgeWrite> _write(String woNumber, {required BridgeEvent? current, required BridgeEvent? next}) {
    if (current == null) return [if (next != null) (kind: BridgeWriteKind.created, event: next)];
    if (current.status == BridgeEventStatus.pending) {
      return [(kind: BridgeWriteKind.same, event: next ?? current.copyWith(status: BridgeEventStatus.dismissed))];
    }
    return [
      (
        kind: BridgeWriteKind.reversal,
        event: BridgeEvent(
          eventId: '${current.eventId}-rev-1',
          kind: BridgeEventKind.reversal,
          direction: current.direction == BridgeEventDirection.moneyIn
              ? BridgeEventDirection.moneyOut
              : BridgeEventDirection.moneyIn,
          amountCents: current.amountCents,
          occurredOn: current.occurredOn,
          fundingKey: current.fundingKey,
          description: '$woNumber · estorno',
          reference: current.reference,
          reversesEventId: current.eventId,
          status: BridgeEventStatus.pending,
        ),
      ),
      if (next != null) (kind: BridgeWriteKind.created, event: next),
    ];
  }

  /// The same words with the final number.
  static String renumbered(BridgeEvent event, String woNumber) =>
      '$woNumber${event.description.substring(event.description.indexOf(' · '))}';

  /// Event of a payment after a correction. The number that follows, and not another at random: the
  /// same correction made twice stays one.
  static String eventIdAfter(BridgeEvent current) {
    if (current.status == BridgeEventStatus.pending) return current.eventId;
    final at = current.eventId.lastIndexOf('-') + 1;
    return '${current.eventId.substring(0, at)}${int.parse(current.eventId.substring(at)) + 1}';
  }

  /// False when Finance has nothing to know, as a deposit that after all was a payment.
  static bool movesMoney(TechPayment before, TechPayment after) =>
      _direction(before) != _direction(after) ||
      before.amountCents != after.amountCents ||
      before.receivedOn != after.receivedOn ||
      before.fundingKey != after.fundingKey;

  static BridgeEventDirection _direction(TechPayment payment) =>
      payment.kind == TechPaymentKind.refund ? BridgeEventDirection.moneyOut : BridgeEventDirection.moneyIn;
}
