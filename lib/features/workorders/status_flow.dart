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
import '../../domain/refusal.dart';
import '../../domain/workorders/work_order_rules.dart';
import 'status_dialogs.dart';

/// Takes [order] to the state [to], asking first for what that state needs (RF-TECH-09, 13…15, 78).
Future<void> changeStatus(BuildContext context, WidgetRef ref, Doc<TechWorkOrder> order, WoStatus to) async {
  final value = order.value;
  var askForCode = false;
  final StatusChange? change;
  if (value.status == WoStatus.closed) {
    change = StatusChange(to);
  } else if (to == WoStatus.closed) {
    change = await showDialog<StatusChange>(context: context, builder: (context) => const ClosureDialog());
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
  // The question may have been open for a while: the change is made on what is stored now.
  final current = ref.read(workOrdersProvider).value?.find(order.id);
  final accepted = change;
  late final TechWorkOrder after;
  final done = await attempt(context, () async {
    if (current == null || current.value.status != value.status) {
      throw const RefusedException(Refusal.workOrderChanged);
    }
    after = ref.read(workOrderActionsProvider).changeStatus(current, accepted);
  });
  if (!done || !context.mounted) return;
  _offerUndo(context, order.id, before: current!.value, after: after);
  if (askForCode) unawaited(context.push(Routes.unlockCode(value.deviceId, workOrderId: order.id)));
}

/// It outlives the page, so it keeps nothing of it.
void _offerUndo(BuildContext context, String id, {required TechWorkOrder before, required TechWorkOrder after}) {
  final container = ProviderScope.containerOf(context, listen: false);
  final messenger = ScaffoldMessenger.of(context);
  showUndo(context, '${WorkOrderRules.number(after)}: ${TechStrings.statuses[after.status]}', () {
    try {
      container
          .read(workOrderActionsProvider)
          .undo(container.read(workOrdersProvider).value?.find(id), before: before, after: after);
    } on RefusedException catch (refused) {
      messenger.showSnackBar(SnackBar(content: Text(TechStrings.refusal(refused.refusal))));
    }
  });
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
