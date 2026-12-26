import 'dart:math';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/doc.dart';

import '../../domain/bridge/bridge_rules.dart';
import '../../domain/payments/funding_rules.dart';
import '../../domain/payments/payment_rules.dart';
import '../../domain/refusal.dart';
import '../../domain/workorders/work_order_rules.dart';
import '../workorders/work_order_repository.dart';

typedef PaymentDraft = ({TechPaymentKind kind, Money amount, TechPaymentMethod method, LisbonDate on});

/// Money received from the client or given back (RF-TECH-25…27, 33). The work order and the event for
/// castros-finance are written together.
final class PaymentActions {
  const PaymentActions(this._repository, this._now, this._random);

  final WorkOrderRepository _repository;
  final DateTime Function() _now;
  final Random _random;

  void record(Doc<TechWorkOrder>? order, PaymentDraft draft, TechMethodFunding funding) {
    if (order == null) throw const RefusedException(Refusal.workOrderChanged);
    final id = PaymentRules.newId(_now(), _random);
    final payment = TechPayment(
      kind: draft.kind,
      amountCents: draft.amount,
      method: draft.method,
      receivedOn: draft.on,
      fundingKey: FundingRules.keyOf(funding, draft.method),
      eventId: BridgeRules.paymentEventId(order.id, id),
    );
    _repository.savePayment(order, id, _checked(order.value, id, payment), _events(order, id, payment));
  }

  /// [before] is the payment as the owner saw it, and [event] its event. When Finance already dealt
  /// with it, this needs the server: two phones must not both correct it.
  Future<void> correct(
    Doc<TechWorkOrder>? order,
    String id,
    PaymentDraft draft,
    TechMethodFunding funding, {
    required TechPayment before,
    required BridgeEvent? event,
  }) => _change(order, id, before, event, (current) {
    final after = before.copyWith(
      kind: draft.kind,
      amountCents: draft.amount,
      method: draft.method,
      receivedOn: draft.on,
      // The settings may have changed since: only another method moves the money elsewhere.
      fundingKey: draft.method == before.method ? before.fundingKey : FundingRules.keyOf(funding, draft.method),
    );
    return BridgeRules.movesMoney(before, after) ? after.copyWith(eventId: BridgeRules.eventIdAfter(current)) : after;
  });

  /// It stays in the list and no longer counts.
  Future<void> annul(
    Doc<TechWorkOrder>? order,
    String id, {
    required TechPayment before,
    required BridgeEvent? event,
  }) => _change(order, id, before, event, (_) => before.copyWith(annulledAt: _now()));

  Future<void> _change(
    Doc<TechWorkOrder>? order,
    String id,
    TechPayment before,
    BridgeEvent? event,
    TechPayment Function(BridgeEvent current) change,
  ) async {
    if (order == null || order.value.payments?[id] != before || before.annulledAt != null) {
      throw const RefusedException(Refusal.workOrderChanged);
    }
    // Not on this phone: only the server knows whether Finance already dealt with it.
    if (event == null || event.eventId != before.eventId) throw const RefusedException(Refusal.needsConnection);
    final after = change(event);
    if (after == before) return;
    final changed = _checked(order.value, id, after);
    final events = _events(order, id, after, before: before, current: event);
    if (events.any((write) => write.kind == BridgeWriteKind.reversal)) {
      await _repository.reversePayment(order.id, id, before: before, after: after, events: events);
    } else {
      _repository.savePayment(order, id, changed, events);
    }
  }

  /// The client never gets back more than was paid.
  static TechWorkOrder _checked(TechWorkOrder order, String id, TechPayment payment) {
    final after = PaymentRules.withPayment(order, id, payment);
    final paid = PaymentRules.summary(after).paid;
    if (paid.isNegative && paid.cents < PaymentRules.summary(order).paid.cents) {
      throw const RefusedException(Refusal.refundTooHigh);
    }
    return after;
  }

  static List<BridgeWrite> _events(
    Doc<TechWorkOrder> order,
    String id,
    TechPayment after, {
    TechPayment? before,
    BridgeEvent? current,
  }) => BridgeRules.payment(
    woId: order.id,
    woNumber: WorkOrderRules.number(order.value),
    paymentId: id,
    after: after,
    before: before,
    current: current,
  );
}
