import 'dart:async';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/parts_now.dart';
import '../../app/providers.dart';
import '../../app/routes.dart';
import '../../app/strings.dart';
import '../../app/widgets/feedback.dart';
import '../../app/widgets/stock_picker.dart';
import '../../app/widgets/stored_code.dart';
import '../../app/widgets/work_order_undo.dart';
import '../../domain/parts/closure_rules.dart';
import '../../domain/parts/part_rules.dart';
import '../../domain/payments/payment_rules.dart';
import '../../domain/refusal.dart';
import '../../domain/stock/stock_rules.dart';
import '../../domain/workorders/work_order_rules.dart';
import 'closure_flow.dart';
import 'document_flow.dart';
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
  if (to == WoStatus.closed) return _close(context, ref, order);
  var askForCode = false;
  final StatusChange? change;
  if (value.status == WoStatus.closed) {
    change = await _askReopening(context, ref, order) ? StatusChange(to) : null;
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
    (current, parts, items) => ref
        .read(workOrderActionsProvider)
        .changeStatus(current, accepted, parts: parts, items: items, claimed: claimedParts(ref, order.id)),
  );
  if (!done || !context.mounted) return;
  if (askForCode) unawaited(context.push(Routes.unlockCode(value.deviceId, workOrderId: order.id)));
}

/// The client accepted the quote. [to] skips waiting for the parts.
Future<void> approveQuote(BuildContext context, WidgetRef ref, Doc<TechWorkOrder> order, {WoStatus? to}) async {
  final on = await showDialog<LisbonDate>(
    context: context,
    builder: (context) => ApprovalDialog(order.value.quote!, to: to, shortages: _shortages(ref, order)),
  );
  if (on == null || !context.mounted) return;
  await _run(
    context,
    ref,
    order,
    (current, parts, items) => ref
        .read(quoteActionsProvider)
        .approve(current, parts, on: on, to: to, items: items, claimed: claimedParts(ref, order.id)),
  );
}

/// Parts of the quote that the stock does not have enough of.
List<String> _shortages(WidgetRef ref, Doc<TechWorkOrder> order) {
  final items = ref.read(stockProvider).value;
  final parts = ref.read(partsProvider(order.id)).value;
  return [
    for (final line in order.value.quoteInternal?.input.lines ?? const <TechQuoteLineInput>[])
      if (items?.find(line.stockItemId)?.value case final item?)
        if (parts?.find(line.id)?.value case final part
            when item.quantityOnHand +
                    (part != null && part.deletedAt == null && part.stockItemId == line.stockItemId
                        ? part.quantity
                        : 0) <
                line.quantity)
          '${line.description}: ${stockNote(item, line.quantity)}',
  ];
}

/// Cancelled: why, and what happens to the parts that were bought (RF-TECH-13).
Future<void> _close(BuildContext context, WidgetRef ref, Doc<TechWorkOrder> order, {TechClosureReason? reason}) async {
  final parts = [...PartRules.current(ref.read(partsProvider(order.id)).value?.docs ?? const [])];
  final claimed = claimedParts(ref, order.id);
  final hasBought = parts.any((part) => PartRules.isUndecided(part.value) && !claimed.contains(part.id));
  final change = await showDialog<StatusChange>(
    context: context,
    builder: (context) => ClosureDialog(
      reason: reason,
      hasBought: hasBought,
      hasStock: parts.any(
        (part) => PartRules.isFromStock(part.value) && PartRules.isHere(part.value) && !claimed.contains(part.id),
      ),
    ),
  );
  if (change == null || !context.mounted) return;
  final destinations = hasBought
      ? await askDestinations(context, order.value, parts, action: 'Concluir como cancelada', claimed: claimed)
      : ClosureRules.later;
  if (destinations == null || !context.mounted) return;
  await _run(
    context,
    ref,
    order,
    (current, parts, items) => ref
        .read(workOrderActionsProvider)
        .changeStatus(
          current,
          change,
          parts: parts,
          items: items,
          destinations: destinations,
          claimed: claimedParts(ref, order.id),
        ),
  );
}

/// Some of its parts may not be there any more.
Future<bool> _askReopening(BuildContext context, WidgetRef ref, Doc<TechWorkOrder> order) async {
  final parts = ref.read(partsProvider(order.id)).value?.docs ?? const [];
  final items = ref.read(stockProvider).value;
  final gone = [
    if (items != null)
      for (final part in ClosureRules.gone(
        order.value,
        parts,
        stock: Stock(items.docs, at: DateTime.now(), on: today(), claimed: claimedParts(ref, order.id)),
      ))
        TechStrings.partName(part),
  ];
  return gone.isEmpty ||
      await confirm(
        context,
        title: 'Reabrir a reparação?',
        body: [
          if (gone.length == 1)
            'Já não volta: ${gone.single}. Foi devolvida ao fornecedor ou já saiu do stock, e continua a contar no custo.'
          else
            'Já não voltam: ${gone.join(', ')}. Foram devolvidas ao fornecedor ou já saíram do stock, e continuam a '
                'contar no custo.',
          'Se ainda precisar, adicione outra peça.',
        ].join(' '),
        action: 'Reabrir',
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
      await _run(context, ref, order, (current, _, _) => ref.read(quoteActionsProvider).putBack(current));
      return;
    }
  }
  await _close(context, ref, order, reason: TechClosureReason.quoteDeclined);
}

/// The question may have been open for a while: the change is made on what is stored now.
Future<bool> _run(
  BuildContext context,
  WidgetRef ref,
  Doc<TechWorkOrder> asked,
  WorkOrderOutcome Function(Doc<TechWorkOrder> current, List<Doc<TechPart>> parts, DocList<TechStockItem>? items)
  change,
) async {
  final current = ref.read(workOrdersProvider).value?.find(asked.id);
  late final WorkOrderOutcome outcome;
  final done = await attempt(context, () async {
    if (current == null || current.value.status != asked.value.status || current.value.quote != asked.value.quote) {
      throw const RefusedException(Refusal.workOrderChanged);
    }
    outcome = change(current, ref.read(partsProvider(asked.id)).value?.docs ?? const [], ref.read(stockProvider).value);
  });
  if (done && context.mounted && outcome.order.status != current!.value.status) {
    await _askForMoney(context, ref, asked.id, outcome.order);
    if (!context.mounted) return done;
    if (outcome.order.status == WoStatus.delivered) await offerSummary(context, ref, asked.id);
    if (!context.mounted) return done;
    if ((outcome.order.returnShipments?.length ?? 0) != (current.value.returnShipments?.length ?? 0)) {
      // Something was sent and Finance told: it is annulled there, and not by one touch.
      showMessage(context, '${WorkOrderRules.number(outcome.order)}: ${TechStrings.statuses[outcome.order.status]}');
    } else {
      offerUndo(context, asked.id, before: current.value, outcome: outcome);
    }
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
