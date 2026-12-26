import 'dart:math';

import 'package:castros_contracts/castros_contracts.dart';

/// What the client paid and still owes. [due] is null while there is no final price to charge.
typedef PaymentSummary = ({TechPaymentStatus status, Money paid, Money deposit, Money? due});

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

  /// Internal (RF-TECH-28). Null while there is no final price; the loss of a cancelled one comes
  /// with the destination of its parts.
  static Money? profit(TechWorkOrder order) => order.status == TechWorkOrderStatus.closed
      ? null
      : switch (order.finalPriceCents) {
          final price? => price - order.partsCostCents - order.shippingCostCents,
          null => null,
        };
}
