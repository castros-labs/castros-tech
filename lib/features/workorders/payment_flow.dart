import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/widgets/feedback.dart';
import 'payment_dialog.dart';

/// Asks for a payment of [order] and records it. [intro] says why it is asked now.
Future<void> recordPayment(
  BuildContext context,
  WidgetRef ref,
  String orderId,
  TechWorkOrder order, {
  String? intro,
}) async {
  final answer = await showDialog<PaymentAnswer>(
    context: context,
    builder: (context) => PaymentDialog(order, intro: intro),
  );
  final draft = answer?.draft;
  if (draft == null || !context.mounted) return;
  await attempt(
    context,
    () async => ref
        .read(paymentActionsProvider)
        // The question may have been open for a while.
        .record(ref.read(workOrdersProvider).value?.find(orderId), draft, ref.read(fundingProvider).methods),
  );
}

/// Corrects or annuls the payment [id].
Future<void> changePayment(BuildContext context, WidgetRef ref, Doc<TechWorkOrder> order, String id) async {
  final before = order.value.payments![id]!;
  final answer = await showDialog<PaymentAnswer>(
    context: context,
    builder: (context) => PaymentDialog(order.value, payment: before),
  );
  if (answer == null || !context.mounted) return;
  final event = ref.read(bridgeEventsProvider(order.id)).value?.find(before.eventId)?.value;
  final isSeen = event != null && event.status != BridgeEventStatus.pending;
  final draft = answer.draft;
  if (draft == null) {
    final accepted = await confirm(
      context,
      title: 'Anular este movimento?',
      body: [
        'Continua na lista, mas deixa de contar.',
        if (isSeen) 'A Finance já o tratou: vai receber um estorno para confirmar.',
      ].join(' '),
      action: 'Anular',
    );
    if (!accepted || !context.mounted) return;
  }
  await attempt(context, () {
    final current = ref.read(workOrdersProvider).value?.find(order.id);
    final actions = ref.read(paymentActionsProvider);
    return draft == null
        ? actions.annul(current, id, before: before, event: event)
        : actions.correct(current, id, draft, ref.read(fundingProvider).methods, before: before, event: event);
  });
}
