import 'dart:async';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/routes.dart';
import '../../app/strings.dart';
import '../../app/widgets/feedback.dart';
import '../../app/widgets/stored_code.dart';
import '../../app/widgets/work_order_undo.dart';
import '../../domain/payments/payment_rules.dart';
import '../../domain/refusal.dart';
import '../../domain/workorders/quote_rules.dart';
import '../../domain/workorders/work_order_rules.dart';
import 'payment_flow.dart';
import 'status_dialogs.dart';

/// Takes [order] to the state [to], asking first for what that state needs (RF-TECH-09, 13…15, 78).
Future<void> changeStatus(BuildContext context, WidgetRef ref, Doc<TechWorkOrder> order, WoStatus to) async {
  final value = order.value;
  switch (WorkOrderRules.check(value, StatusChange(to), today: today())) {
    // "Aguarda Aprovação" starts with the quote.
    case StatusIssue.needsQuote:
      unawaited(context.push(Routes.quote(order.id)));
      return;
    case StatusIssue.needsApproval:
      return approveQuote(context, ref, order, to: to);
    default:
  }
  var askForCode = false;
  final StatusChange? change;
  if (value.status == WoStatus.closed) {
    change = StatusChange(to);
  } else if (to == WoStatus.closed) {
    change = await _askClosure(context, order.value);
  } else if (value.status == WoStatus.delivered && to == WoStatus.inWarranty) {
    final answer = await _askReturn(context, ref, order);
    askForCode = answer?.askForCode ?? false;
    change = answer?.change;
  } else if (WorkOrderRules.isBack(value, to)) {
    change = await showDialog<StatusChange>(context: context, builder: (context) => ReasonDialog(to));
  } else if (to == WoStatus.delivered) {
    change = await showDialog<StatusChange>(context: context, builder: (context) => DeliveryDialog(value));
  } else if (to == WoStatus.ready && (value.resolution ?? '').isEmpty) {
    change = await showDialog<StatusChange>(context: context, builder: (context) => const ResolutionDialog());
  } else {
    change = StatusChange(to);
  }
  if (change == null || !context.mounted) return;
  final accepted = change;
  final done = await _run(
    context,
    ref,
    order,
    (current, parts) => ref.read(workOrderActionsProvider).changeStatus(current, accepted, parts: parts),
  );
  if (!done || !context.mounted) return;
  if (askForCode) unawaited(context.push(Routes.unlockCode(value.deviceId, workOrderId: order.id)));
}

/// The client accepted the quote. [to] skips waiting for the parts.
Future<void> approveQuote(BuildContext context, WidgetRef ref, Doc<TechWorkOrder> order, {WoStatus? to}) async {
  final on = await showDialog<LisbonDate>(
    context: context,
    builder: (context) => ApprovalDialog(order.value.quote!, to: to),
  );
  if (on == null || !context.mounted) return;
  await _run(
    context,
    ref,
    order,
    (current, parts) => ref.read(quoteActionsProvider).approve(current, parts, on: on, to: to),
  );
}

/// The client did not accept it: back to the one approved before, or the end of the work order.
Future<void> declineQuote(BuildContext context, WidgetRef ref, Doc<TechWorkOrder> order) async {
  final previous = order.value.previousQuote;
  if (previous != null) {
    final total = TechStrings.euros(previous.quote.totalCents);
    final isPutBack = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('O cliente recusou o novo orçamento'),
        content: Text(
          'Pode repor o orçamento aprovado antes, de $total: a reparação volta a '
          '${TechStrings.statuses[previous.status]}. Ou terminá-la como cancelada.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Terminar')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Repor o aprovado')),
        ],
      ),
    );
    if (isPutBack == null || !context.mounted) return;
    if (isPutBack) {
      await _run(context, ref, order, (current, _) => ref.read(quoteActionsProvider).putBack(current));
      return;
    }
  }
  final change = await _askClosure(context, order.value, reason: TechClosureReason.quoteDeclined);
  if (change == null || !context.mounted) return;
  await _run(context, ref, order, (current, _) => ref.read(workOrderActionsProvider).changeStatus(current, change));
}

/// A part arrived, or did not after all.
Future<void> receivePart(
  BuildContext context,
  WidgetRef ref,
  Doc<TechWorkOrder> order,
  String partId, {
  required bool isHere,
}) => _run(
  context,
  ref,
  order,
  (current, parts) => ref.read(quoteActionsProvider).receive(current, parts, partId, isHere: isHere),
);

Future<StatusChange?> _askClosure(BuildContext context, TechWorkOrder order, {TechClosureReason? reason}) =>
    showDialog<StatusChange>(
      context: context,
      builder: (context) => ClosureDialog(reason: reason, hasParts: !order.partsCostCents.isZero),
    );

/// The question may have been open for a while: the change is made on what is stored now.
Future<bool> _run(
  BuildContext context,
  WidgetRef ref,
  Doc<TechWorkOrder> asked,
  QuoteOutcome Function(Doc<TechWorkOrder> current, List<Doc<TechPart>> parts) change,
) async {
  final current = ref.read(workOrdersProvider).value?.find(asked.id);
  late final QuoteOutcome outcome;
  final done = await attempt(context, () async {
    if (current == null || current.value.status != asked.value.status || current.value.quote != asked.value.quote) {
      throw const RefusedException(Refusal.workOrderChanged);
    }
    outcome = change(current, ref.read(partsProvider(asked.id)).value?.docs ?? const []);
  });
  if (done && context.mounted && outcome.order.status != current!.value.status) {
    await _askForMoney(context, ref, asked.id, outcome.order);
    if (!context.mounted) return done;
    offerUndo(context, asked.id, before: current.value, outcome: outcome);
  }
  return done;
}

/// The moments when money usually changes hands: the delivery, and the end without a repair.
Future<void> _askForMoney(BuildContext context, WidgetRef ref, String orderId, TechWorkOrder after) async {
  final (status: _, :paid, deposit: _, :due) = PaymentRules.summary(after);
  final intro = after.status == WoStatus.delivered && due != null && due.isPositive
      ? 'A reparação foi entregue. O cliente pagou?'
      : after.status == WoStatus.closed && paid.isPositive
      ? 'O cliente tinha pago ${PtFormat.money(paid)}. Já devolveu?'
      : null;
  if (intro != null) await recordPayment(context, ref, orderId, after, intro: intro);
}

/// "Em Garantia": inside the period or by exception, and whether the unlock code is needed.
Future<({StatusChange change, bool askForCode})?> _askReturn(
  BuildContext context,
  WidgetRef ref,
  Doc<TechWorkOrder> order,
) async {
  final covered = WorkOrderRules.isCovered(order.value, today());
  if (!covered) {
    final until = order.value.repairWarranty.until;
    final accepted = await confirm(
      context,
      title: 'Aceitar fora da garantia?',
      body: until == null
          ? 'Esta reparação foi entregue sem garantia.'
          : 'A garantia terminou a ${PtFormat.date(until)}.',
      action: 'Aceitar',
    );
    if (!accepted || !context.mounted) return null;
  }
  final isNeeded = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text(TechStrings.isCodeNeeded),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Não')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Sim')),
      ],
    ),
  );
  if (isNeeded == null || !context.mounted) return null;
  StatusChange change({String? note}) => StatusChange(WoStatus.inWarranty, confirmed: !covered, note: note);
  if (!isNeeded) return (change: change(note: TechStrings.codeNotNeeded), askForCode: false);
  final device = ref.read(devicesProvider).value?.find(order.value.deviceId);
  final code = device?.value.unlockCode;
  if (device == null || code == null) return (change: change(), askForCode: device != null);
  final isSame = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      content: StoredCode(code),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Alterar')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Sim')),
      ],
    ),
  );
  if (isSame == null || !context.mounted) return null;
  if (isSame) ref.read(deviceActionsProvider).confirmCode(device, order.id);
  return (change: change(), askForCode: !isSame);
}
