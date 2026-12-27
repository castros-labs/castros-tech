import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/strings.dart';
import '../../app/widgets/feedback.dart';
import '../../app/widgets/stock_picker.dart';
import '../../app/widgets/work_order_undo.dart';
import '../../application/parts/part_actions.dart';
import '../../domain/bridge/bridge_rules.dart';
import '../../domain/parts/part_rules.dart';
import '../../domain/workorders/quote_rules.dart';
import '../../domain/refusal.dart';
import 'part_dialogs.dart';
import 'purchase_page.dart';

/// The question may have been open for a while: every change is made on what is stored now.
PartsNow partsNow(WidgetRef ref, String orderId) {
  final order = ref.read(workOrdersProvider).value?.find(orderId);
  if (order == null) throw const RefusedException(Refusal.workOrderChanged);
  return (
    order: order,
    parts: ref.read(partsProvider(orderId)).value?.docs ?? const [],
    events: ref.read(bridgeEventsProvider(orderId)).value,
    items: ref.read(stockProvider).value,
  );
}

Future<PurchaseDraft?> _askPurchase(BuildContext context, List<Doc<TechPart>> parts) =>
    Navigator.of(context).push(MaterialPageRoute<PurchaseDraft>(builder: (context) => PurchasePage(parts)));

/// Records the purchase of [parts], or of the ones the owner leaves chosen.
Future<void> buyParts(BuildContext context, WidgetRef ref, String orderId, List<Doc<TechPart>> parts) async {
  final draft = await _askPurchase(context, parts);
  if (draft == null || !context.mounted) return;
  late final PartsNow now;
  late final WorkOrderOutcome outcome;
  final done = await attempt(context, () async {
    now = partsNow(ref, orderId);
    outcome = ref.read(partActionsProvider).buy(now, draft, ref.read(priceBookProvider).value);
  });
  if (!done || !context.mounted) return;
  // With the last one already in hand, the repair can start.
  final hasMoved = outcome.order.status != now.order.value.status;
  showMessage(
    context,
    hasMoved ? 'Compra registada: ${TechStrings.statuses[outcome.order.status]}' : 'Compra registada',
  );
}

Future<void> correctPurchase(BuildContext context, WidgetRef ref, String orderId, Doc<TechPart> part) async {
  final draft = await _askPurchase(context, [part]);
  if (draft == null || !context.mounted) return;
  final isSeen = _isSeen(ref, orderId, part.value);
  final done = await attempt(
    context,
    () => ref
        .read(partActionsProvider)
        .correct(partsNow(ref, orderId), part.id, draft, ref.read(priceBookProvider).value, before: part.value),
  );
  if (!done || !context.mounted) return;
  final after = part.value.copyWith(
    orderedOn: draft.orderedOn,
    unitCostCents: draft.unitCosts[part.id],
    shippingCents: draft.shipping,
    fundingKey: draft.fundingKey,
  );
  showMessage(
    context,
    isSeen && BridgeRules.movesPurchase(part.value, after)
        ? 'Compra corrigida. Confirme o estorno na Finance.'
        : 'Compra corrigida',
  );
}

Future<void> cancelPurchase(BuildContext context, WidgetRef ref, String orderId, Doc<TechPart> part) async {
  final isHere = PartRules.isHere(part.value);
  final accepted = await confirm(
    context,
    title: isHere ? 'Anular esta compra?' : 'Anular esta encomenda?',
    body: [
      isHere
          ? 'A peça continua cá, com o custo do orçamento.'
          : PartRules.isDropped(part.value)
          ? 'A peça sai da reparação.'
          : 'A peça volta a ficar por comprar.',
      if (_isSeen(ref, orderId, part.value)) 'A Finance já a tratou: vai receber um estorno para confirmar.',
    ].join(' '),
    action: 'Anular',
  );
  if (!accepted || !context.mounted) return;
  await attempt(
    context,
    () => ref.read(partActionsProvider).cancel(partsNow(ref, orderId), part.id, before: part.value),
  );
}

Future<void> receivePart(BuildContext context, WidgetRef ref, String orderId, Doc<TechPart> part) async {
  final on = await showDialog<LisbonDate>(context: context, builder: (context) => ArrivalDialog(part.value));
  if (on == null || !context.mounted) return;
  await _run(context, ref, orderId, (actions, now) => actions.arrive(now, part.id, on));
}

Future<void> putPartBack(BuildContext context, WidgetRef ref, String orderId, String id) =>
    _run(context, ref, orderId, (actions, now) => actions.putBack(now, id));

Future<void> setPartInstalled(
  BuildContext context,
  WidgetRef ref,
  String orderId,
  String id, {
  required bool isInstalled,
}) => _run(context, ref, orderId, (actions, now) => actions.setInstalled(now, id, isInstalled: isInstalled));

Future<void> addExtraPart(BuildContext context, WidgetRef ref, Doc<TechWorkOrder> order) async {
  final draft = await showDialog<ExtraDraft>(
    context: context,
    builder: (context) => ExtraPartDialog(order.value.deviceSnapshot, canQuote: QuoteRules.canIssue(order.value)),
  );
  if (draft == null || !context.mounted) return;
  await _run(context, ref, order.id, (actions, now) => actions.addExtra(now, draft));
}

Future<void> useStock(BuildContext context, WidgetRef ref, String orderId, Doc<TechPart> part) async {
  final item = await pickFromStock(context, model: part.value.model);
  if (item == null || !context.mounted) return;
  if (item.value.quantityOnHand < part.value.quantity) {
    final accepted = await confirm(
      context,
      title: 'Usar do stock?',
      body: stockNote(item.value, part.value.quantity),
      action: 'Usar',
    );
    if (!accepted || !context.mounted) return;
  }
  await _run(context, ref, orderId, (actions, now) => actions.useStock(now, part.id, item.id));
}

Future<void> returnToStock(BuildContext context, WidgetRef ref, String orderId, String id) =>
    _run(context, ref, orderId, (actions, now) => actions.returnToStock(now, id));

Future<void> removePart(BuildContext context, WidgetRef ref, String orderId, String id) =>
    _run(context, ref, orderId, (actions, now) => actions.remove(now, id));

/// "Desfazer" when the change moved the work order on.
Future<void> _run(
  BuildContext context,
  WidgetRef ref,
  String orderId,
  WorkOrderOutcome Function(PartActions actions, PartsNow now) change,
) async {
  late final PartsNow now;
  late final WorkOrderOutcome outcome;
  final done = await attempt(context, () async {
    now = partsNow(ref, orderId);
    outcome = change(ref.read(partActionsProvider), now);
  });
  if (done && context.mounted && outcome.order.status != now.order.value.status) {
    offerUndo(context, orderId, before: now.order.value, outcome: outcome);
  }
}

/// Finance already confirmed or ignored its purchase.
bool _isSeen(WidgetRef ref, String orderId, TechPart part) {
  if (!BridgeRules.isTold(part)) return false;
  final event = ref.read(bridgeEventsProvider(orderId)).value?.find(part.bridgeEventId)?.value;
  return event != null && event.status != BridgeEventStatus.pending;
}

/// Parts that can be ordered together.
List<Doc<TechPart>> partsToBuy(Iterable<Doc<TechPart>> parts) => [
  ...PartRules.current(parts).where((part) => PartRules.isPlanned(part.value)),
];
