import 'package:castros_contracts/castros_contracts.dart';

enum BridgeWriteKind { same, reversal, created }

/// An event of `bridge/main/events` to write.
typedef BridgeWrite = ({BridgeWriteKind kind, BridgeEvent event});

/// What tells castros-finance that personal money moved (RF-TECH-31, 33; `events` of
/// `tech-payments.json`). Built from the contract only, with ids that repeat when the write does.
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
      description: describe(woNumber, after),
      reference: BridgeEventReference(woId: woId, woNumber: woNumber, paymentId: paymentId),
      status: BridgeEventStatus.pending,
    );
    if (before == null) return [(kind: BridgeWriteKind.created, event: event(after.eventId))];
    if (current!.status == BridgeEventStatus.pending) {
      return [
        (
          kind: BridgeWriteKind.same,
          event: isAnnulled ? current.copyWith(status: BridgeEventStatus.dismissed) : event(current.eventId),
        ),
      ];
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
      if (!isAnnulled) (kind: BridgeWriteKind.created, event: event(after.eventId)),
    ];
  }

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

  /// Never a name or anything else of the client.
  static String describe(String woNumber, TechPayment payment) =>
      '$woNumber · ${payment.kind == TechPaymentKind.refund ? 'reembolso' : 'pagamento'}';

  static BridgeEventDirection _direction(TechPayment payment) =>
      payment.kind == TechPaymentKind.refund ? BridgeEventDirection.moneyOut : BridgeEventDirection.moneyIn;
}
