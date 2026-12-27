import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/strings.dart';
import '../../app/widgets/feedback.dart';
import '../../app/widgets/invoices.dart';
import '../../app/widgets/stock_picker.dart';
import '../../app/widgets/work_order_undo.dart';
import '../../application/parts/part_actions.dart';
import '../../domain/bridge/bridge_rules.dart';
import '../../domain/files/invoice_rules.dart';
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

Future<PurchaseAnswer?> _askPurchase(BuildContext context, List<Doc<TechPart>> parts) =>
    Navigator.of(context).push(MaterialPageRoute<PurchaseAnswer>(builder: (context) => PurchasePage(parts)));

/// Records the purchase of [parts], or of the ones the owner leaves chosen.
Future<void> buyParts(BuildContext context, WidgetRef ref, String orderId, List<Doc<TechPart>> parts) async {
  final answer = await _askPurchase(context, parts);
  if (answer == null || !context.mounted) return;
  final (purchase: draft, :invoices) = answer;
  late final PartsNow now;
  late final WorkOrderOutcome outcome;
  final done = await attempt(context, () async {
    now = partsNow(ref, orderId);
    outcome = ref.read(partActionsProvider).buy(now, draft, ref.read(priceBookProvider).value);
  });
  if (!done) return ref.read(invoicesProvider).dropAll(invoices);
  final purchase = Purchase.parts(now.order, [...draft.unitCosts.keys], draft.orderedOn);
  final isKept = await keepInvoices(ref, purchase, invoices);
  if (!context.mounted) return;
  // With the last one already in hand, the repair can start.
  final hasMoved = outcome.order.status != now.order.value.status;
  showMessage(
    context,
    [
      hasMoved ? 'Compra registada: ${TechStrings.statuses[outcome.order.status]}' : 'Compra registada',
      if (!isKept) TechStrings.invoiceNotStored,
    ].join('. '),
  );
}

Future<void> correctPurchase(BuildContext context, WidgetRef ref, String orderId, Doc<TechPart> part) async {
  final draft = (await _askPurchase(context, [part]))?.purchase;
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
      if (InvoiceRules.of(ref.read(invoicesOfProvider((of: InvoiceOf.order, id: orderId))).value, part.id) > 0)
        'A fatura vai para o lixo do Google Drive, a não ser que seja também de outra peça.',
    ].join(' '),
    action: 'Anular',
  );
  if (!accepted || !context.mounted) return;
  final invoices = ref.read(invoicesProvider);
  final done = await attempt(
    context,
    () => ref.read(partActionsProvider).cancel(partsNow(ref, orderId), part.id, before: part.value),
  );
  if (done) invoices.partAnnulled(orderId, part.id);
}

/// The invoices of [part], and those that it shares with other parts (RF-TECH-19).
Future<void> openPartInvoices(BuildContext context, WidgetRef ref, Doc<TechWorkOrder> order, Doc<TechPart> part) =>
    openInvoices(
      context,
      Purchase.parts(order, [part.id], part.value.orderedOn!),
      name: TechStrings.partName(part.value),
      askPurchase: (context) => _askInvoiceParts(context, ref, order.id, part.id),
    );

/// The parts that a new invoice is of. Only asked when there are others.
Future<Purchase?> _askInvoiceParts(BuildContext context, WidgetRef ref, String orderId, String partId) async {
  final (:order, :parts, events: _, items: _) = partsNow(ref, orderId);
  final stored = ref.read(invoicesOfProvider((of: InvoiceOf.order, id: orderId))).value;
  final part = parts.firstWhere((part) => part.id == partId);
  final others = [
    for (final other in parts)
      if (other.id != partId &&
          other.value.deletedAt == null &&
          PartRules.isBought(other.value) &&
          InvoiceRules.room(InvoiceRules.of(stored, other.id)) > 0)
        other,
  ];
  final ids = others.isEmpty
      ? const <String>{}
      : await showDialog<Set<String>>(
          context: context,
          builder: (context) => InvoicePartsDialog(others, suggested: InvoiceRules.samePurchase(parts, partId)),
        );
  return ids == null ? null : Purchase.parts(order, [partId, ...ids], part.value.orderedOn!);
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
