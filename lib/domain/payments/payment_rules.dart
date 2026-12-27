import 'dart:math';

import 'package:castros_contracts/castros_contracts.dart';

/// What the client paid and still owes. [due] is null while there is no final price to charge.
typedef PaymentSummary = ({TechPaymentStatus status, Money paid, Money deposit, Money? due});

typedef WorkOrderCost = ({Money parts, Money shipping, Money returnShipping, Money refunds, Money total});

/// Payments of a work order (docs/04-domain/pricing-payments-profit.md; `paymentStatus` of
/// `tech-pricing.json`, `totals` and `profit` of `tech-payments.json`). They are always added up from
/// `payments`: the summary kept in the work order can be behind.
abstract final class PaymentRules {
  /// Milliseconds and three random digits: two phones without a connection never choose the same.
  static String newId(DateTime at, Random random) => '${at.millisecondsSinceEpoch * 1000 + random.nextInt(1000)}';

  /// What it adds to the money received.
  static Money signed(TechPayment payment) =>
      payment.kind == TechPaymentKind.refund ? -payment.amountCents : payment.amountCents;

  static PaymentSummary summary(TechWorkOrder order) {
    final counted = (order.payments ?? const {}).values.where((payment) => payment.annulledAt == null);
    final paid = Money.sum(counted.map(signed));
    final isClosed = order.status == TechWorkOrderStatus.closed;
    final price = isClosed ? null : order.finalPriceCents;
    return (
      status: isClosed
          ? (paid.isPositive ? TechPaymentStatus.depositToRefund : TechPaymentStatus.settled)
          : price != null && paid.cents >= price.cents
          ? TechPaymentStatus.paid
          : paid.isPositive
          ? TechPaymentStatus.partial
          : TechPaymentStatus.unpaid,
      paid: paid,
      deposit: Money.sum(
        counted.where((payment) => payment.kind == TechPaymentKind.deposit).map((payment) => payment.amountCents),
      ),
      due: price == null ? null : Money(max(price.cents - paid.cents, 0)),
    );
  }

  /// [order] with its summary brought up to date.
  static TechWorkOrder withSummary(TechWorkOrder order) {
    final (:status, :paid, :deposit, due: _) = summary(order);
    return order.copyWith(
      payment: TechPaymentState(status: status, paidCents: paid.isNegative ? Money.zero : paid, depositCents: deposit),
    );
  }

  static TechWorkOrder withPayment(TechWorkOrder order, String id, TechPayment payment) =>
      withSummary(order.copyWith(payments: {...?order.payments, id: payment}));

  /// What comes in before the repair is ready is a deposit.
  static bool takesDeposit(TechWorkOrder order) =>
      order.deliveredOn == null &&
      order.status != TechWorkOrderStatus.ready &&
      order.status != TechWorkOrderStatus.closed;

  /// Repaired and not paid in full yet: what is owed. Null when nothing is (RF-TECH-51).
  static Money? receivable(TechWorkOrder order) => switch (order.status) {
    TechWorkOrderStatus.ready || TechWorkOrderStatus.delivered || TechWorkOrderStatus.inWarranty => switch (summary(
      order,
    ).due) {
      final due? when due.isPositive => due,
      _ => null,
    },
    _ => null,
  };

  /// The client already has the device and still owes (RF-TECH-55).
  static bool isOverdue(TechWorkOrder order) => order.status != TechWorkOrderStatus.ready && receivable(order) != null;

  /// Cancelled, and the client did not get the money back yet.
  static bool owesDeposit(TechWorkOrder order) => summary(order).status == TechPaymentStatus.depositToRefund;

  /// Internal (RF-TECH-28). Null while there is no final price. Cancelled, it is the loss; null when that
  /// was before the destination of the parts was asked.
  static Money? profit(TechWorkOrder order) {
    final (:total, parts: _, shipping: _, returnShipping: _, refunds: _) = cost(order);
    if (order.status == TechWorkOrderStatus.closed) return order.closure?.undecidedParts == null ? null : -total;
    return switch (order.finalPriceCents) {
      final price? => price - total,
      null => null,
    };
  }

  /// What the work order costs, with what was sent back to the suppliers. A refund counts from the
  /// moment it is expected (`costs` of `tech-cancelled-parts.json`).
  static WorkOrderCost cost(TechWorkOrder order) {
    final shipments = (order.returnShipments ?? const {}).values;
    final returnShipping = Money.sum(shipments.map((shipment) => shipment.shippingCents));
    final refunds = Money.sum(
      shipments.where((shipment) => shipment.refund != TechRefundState.none).map((shipment) => shipment.refundCents),
    );
    return (
      parts: order.partsCostCents,
      shipping: order.shippingCostCents,
      returnShipping: returnShipping,
      refunds: refunds,
      total: order.partsCostCents + order.shippingCostCents + returnShipping - refunds,
    );
  }
}
