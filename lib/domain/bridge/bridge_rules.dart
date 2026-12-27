import 'package:castros_contracts/castros_contracts.dart';

enum BridgeWriteKind { same, reversal, created }

/// What moves money in a claim. The names are the ends of the ids of its events.
enum ClaimMoney {
  ret(BridgeEventKind.partReturnShipping, BridgeEventDirection.moneyOut, 'portes da reclamação'),
  rfd(BridgeEventKind.partRefund, BridgeEventDirection.moneyIn, 'reembolso do fornecedor'),
  retrfd(BridgeEventKind.partReturnShippingRefund, BridgeEventDirection.moneyIn, 'reembolso dos portes');

  const ClaimMoney(this.kind, this.direction, this.words);

  final BridgeEventKind kind;
  final BridgeEventDirection direction;
  final String words;

  String eventId(TechClaim claim) => switch (this) {
    ret => claim.shippingEventId,
    rfd => claim.partRefundEventId,
    retrfd => claim.shippingRefundEventId,
  };
}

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

  static String shippingEventId(String woId, String number) => 'wo-$woId-ret-$number';
  static String refundEventId(String woId, String number) => 'wo-$woId-rfd-$number';
  static String lotEventId(String movementId) => 'stk-$movementId';

  /// Sending parts back to a supplier ([before] is null), correcting it, or annulling it ([after] is
  /// null). The refund is only told once received. [current] finds the events of [before]. [after]
  /// already carries the ids of its events: see [withEventIds].
  static List<BridgeWrite> shipment({
    required String woId,
    required String woNumber,
    required TechReturnShipment? before,
    required TechReturnShipment? after,
    required BridgeEvent? Function(String eventId) current,
  }) => [
    for (final isRefund in const [false, true])
      if ((_money(before, isRefund: isRefund), _money(after, isRefund: isRefund)) case (final old, final next)
          when old != next)
        ..._write(
          woNumber,
          current: old == null ? null : current(_eventId(before!, isRefund: isRefund))!,
          next: next == null
              ? null
              : BridgeEvent(
                  eventId: _eventId(after!, isRefund: isRefund),
                  kind: isRefund ? BridgeEventKind.partRefund : BridgeEventKind.partReturnShipping,
                  direction: isRefund ? BridgeEventDirection.moneyIn : BridgeEventDirection.moneyOut,
                  amountCents: next.amount,
                  occurredOn: next.on,
                  fundingKey: next.fundingKey,
                  description: '$woNumber · ${isRefund ? 'reembolso do fornecedor' : 'portes de devolução'}',
                  reference: BridgeEventReference(woId: woId, woNumber: woNumber),
                  status: BridgeEventStatus.pending,
                ),
        ),
  ];

  /// Events of [shipment] that Finance knows about: the change needs them.
  static List<String> toldEvents(TechReturnShipment shipment) => [
    for (final isRefund in const [false, true])
      if (_money(shipment, isRefund: isRefund) != null) _eventId(shipment, isRefund: isRefund),
  ];

  /// An event that Finance already dealt with, or that stopped counting, is never used again: the money
  /// goes on in the next one.
  static TechReturnShipment withEventIds(
    TechReturnShipment before,
    TechReturnShipment after,
    BridgeEvent? Function(String eventId) current,
  ) {
    String next({required bool isRefund}) {
      final id = _eventId(before, isRefund: isRefund);
      final (old, now) = (_money(before, isRefund: isRefund), _money(after, isRefund: isRefund));
      if (old == null || old == now) return id;
      return now != null && current(id)!.status == BridgeEventStatus.pending ? id : _nextNumber(id);
    }

    return after.copyWith(shippingEventId: next(isRefund: false), refundEventId: next(isRefund: true));
  }

  static String _eventId(TechReturnShipment shipment, {required bool isRefund}) =>
      isRefund ? shipment.refundEventId : shipment.shippingEventId;

  static ({Money amount, LisbonDate on, String fundingKey})? _money(
    TechReturnShipment? shipment, {
    required bool isRefund,
  }) {
    if (shipment == null || isRefund && shipment.refund != TechRefundState.received) return null;
    final amount = isRefund ? shipment.refundCents : shipment.shippingCents;
    final on = isRefund ? shipment.refundedOn : shipment.sentOn;
    final fundingKey = isRefund ? shipment.refundFundingKey : shipment.shippingFundingKey;
    return on == null || fundingKey == null || !amount.isPositive
        ? null
        : (amount: amount, on: on, fundingKey: fundingKey);
  }

  /// A step or a correction of the claim [partId] (`claimEvents` of `tech-warranty.json`). [before] is null
  /// when it opens. [after] already carries the ids of its events: see [withClaimEventIds].
  static List<BridgeWrite> claim({
    required String partId,
    required String woNumber,
    required TechClaim? before,
    required TechClaim after,
    required BridgeEvent? Function(String eventId) current,
  }) => [
    for (final money in ClaimMoney.values)
      if ((claimMoney(before, money), claimMoney(after, money)) case (final old, final next) when old != next)
        ..._write(
          woNumber,
          current: old == null ? null : current(money.eventId(before!))!,
          next: next == null
              ? null
              : BridgeEvent(
                  eventId: money.eventId(after),
                  kind: money.kind,
                  direction: money.direction,
                  amountCents: next.amount,
                  occurredOn: next.on,
                  fundingKey: next.fundingKey,
                  description: '$woNumber · ${money.words}',
                  reference: BridgeEventReference(woId: after.woId, woNumber: woNumber, partId: partId),
                  status: BridgeEventStatus.pending,
                ),
        ),
  ];

  /// What castros-finance knows. Null: nothing moved yet, or it was already paid some other way.
  static ({Money amount, LisbonDate on, String fundingKey})? claimMoney(TechClaim? claim, ClaimMoney money) {
    if (claim == null || claim.deletedAt != null) return null;
    final refund = money == ClaimMoney.rfd ? claim.partRefund : claim.shippingRefund;
    final (amount, on, fundingKey) = money == ClaimMoney.ret
        ? (claim.shipment?.shippingCents, claim.shipment?.shippedOn, claim.shipment?.fundingKey)
        : refund?.state == TechRefundState.received
        ? (refund?.amountCents, refund?.receivedOn, refund?.fundingKey)
        : (null, null, null);
    return amount == null || !amount.isPositive || on == null || fundingKey == null
        ? null
        : (amount: amount, on: on, fundingKey: fundingKey);
  }

  static List<String> toldClaimEvents(TechClaim claim) => [
    for (final money in ClaimMoney.values)
      if (claimMoney(claim, money) != null) money.eventId(claim),
  ];

  /// Like [withEventIds].
  static TechClaim withClaimEventIds(
    String partId,
    TechClaim before,
    TechClaim after,
    BridgeEvent? Function(String eventId) current,
  ) {
    String next(ClaimMoney money) {
      final id = money.eventId(before);
      final (old, now) = (claimMoney(before, money), claimMoney(after, money));
      if (old == null || old == now) return id;
      return now != null && current(id)!.status == BridgeEventStatus.pending
          ? id
          : claimEventId(partId, money, last: id);
    }

    return after.copyWith(
      shippingEventId: next(ClaimMoney.ret),
      partRefundEventId: next(ClaimMoney.rfd),
      shippingRefundEventId: next(ClaimMoney.retrfd),
    );
  }

  /// `part-{id}-ret`, `part-{id}n2-ret`, `part-{id}n3-ret`…
  static String claimEventId(String partId, ClaimMoney money, {String? last}) {
    final end = '-${money.name}';
    return '${partEventId(partId, last: last?.substring(0, last.length - end.length))}$end';
  }

  /// A lot of the stock (RF-TECH-20). Annulled, [current] is its event.
  static List<BridgeWrite> lot(String movementId, TechStockMovement movement, {BridgeEvent? current}) {
    if (!isLotTold(movement)) return const [];
    return _write(
      _stock,
      current: current,
      next: current != null
          ? null
          : BridgeEvent(
              eventId: lotEventId(movementId),
              kind: BridgeEventKind.stockPurchase,
              direction: BridgeEventDirection.moneyOut,
              amountCents: movement.totalCents!,
              occurredOn: movement.movedOn,
              fundingKey: movement.fundingKey!,
              description: '$_stock · compra',
              reference: BridgeEventReference(movementId: movementId),
              status: BridgeEventStatus.pending,
            ),
    );
  }

  static bool isLotTold(TechStockMovement movement) =>
      movement.fundingKey != null && (movement.totalCents?.isPositive ?? false);

  static const _stock = 'Stock';

  /// Recording ([before] is null), correcting or deleting a consumable or a tool (RF-TECH-67; `events`
  /// of `tech-overhead.json`). [current] is the event of [before]. [after] already carries the id of its
  /// event: see [overheadEventId].
  static List<BridgeWrite> overhead(
    String expenseId, {
    required TechOverheadExpense? before,
    required TechOverheadExpense after,
    BridgeEvent? current,
  }) {
    final wasTold = before != null && isOverheadTold(before);
    // Another kind is only another description: it matters while the owner did not confirm it.
    final isRenamed =
        wasTold && isOverheadTold(after) && before.kind != after.kind && current!.status == BridgeEventStatus.pending;
    if (!isRenamed && !movesOverhead(before, after)) return const [];
    // Never what was bought: only the owner needs to know it.
    final source = _overheads[(wasTold ? before : after).kind]!;
    return _write(
      source,
      current: wasTold ? current! : null,
      next: !isOverheadTold(after)
          ? null
          : BridgeEvent(
              eventId: after.bridgeEventId!,
              kind: BridgeEventKind.overheadPurchase,
              direction: BridgeEventDirection.moneyOut,
              amountCents: after.totalCents,
              occurredOn: after.spentOn,
              fundingKey: after.fundingKey!,
              description: '${_overheads[after.kind]} · compra',
              reference: BridgeEventReference(expenseId: expenseId),
              status: BridgeEventStatus.pending,
            ),
    );
  }

  static const _overheads = {TechOverheadKind.consumable: 'Consumíveis', TechOverheadKind.tool: 'Ferramentas'};

  static bool isOverheadTold(TechOverheadExpense expense) =>
      expense.deletedAt == null && expense.fundingKey != null && expense.totalCents.isPositive;

  static bool movesOverhead(TechOverheadExpense? before, TechOverheadExpense after) {
    final (wasTold, isTold) = (before != null && isOverheadTold(before), isOverheadTold(after));
    return wasTold != isTold ||
        isTold &&
            (before!.totalCents != after.totalCents ||
                before.spentOn != after.spentOn ||
                before.fundingKey != after.fundingKey);
  }

  /// The event after [last]: `ovh-{id}`, `ovh-{id}n2`, `ovh-{id}n3`…
  static String overheadEventId(String expenseId, {String? last}) => _following('ovh-$expenseId', last);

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
  static String partEventId(String partId, {String? last}) => _following('part-$partId', last);

  static String _following(String first, String? last) {
    if (last == null) return first;
    final rest = last.substring(first.length);
    return '${first}n${rest.isEmpty ? 2 : int.parse(rest.substring(1)) + 1}';
  }

  /// From [current] to [next]. Null is no money: before the first one, or once it does not count.
  /// [source] is what the money was for: the number of a work order, or a word.
  static List<BridgeWrite> _write(String source, {required BridgeEvent? current, required BridgeEvent? next}) {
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
          description: '$source · estorno',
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
  static String eventIdAfter(BridgeEvent current) =>
      current.status == BridgeEventStatus.pending ? current.eventId : _nextNumber(current.eventId);

  static String _nextNumber(String eventId) {
    final at = eventId.lastIndexOf('-') + 1;
    return '${eventId.substring(0, at)}${int.parse(eventId.substring(at)) + 1}';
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
