import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/parts_now.dart';
import '../../app/providers.dart';
import '../../app/strings.dart';
import '../../app/widgets/feedback.dart';
import '../../app/widgets/refund_dialog.dart';
import '../../domain/bridge/bridge_rules.dart';
import '../../domain/parts/closure_rules.dart';
import '../../domain/workorders/work_order_rules.dart';
import 'destinations_page.dart';
import 'shipment_fields.dart';

/// Asks what happens to the bought parts of [order]. Null when the owner goes back.
Future<Destinations?> askDestinations(
  BuildContext context,
  TechWorkOrder order,
  List<Doc<TechPart>> parts, {
  required String action,
  required Set<String> claimed,
}) => Navigator.of(context).push(
  MaterialPageRoute<Destinations>(
    builder: (context) => DestinationsPage(order, parts, action: action, claimed: claimed),
  ),
);

/// The destinations that were left for later.
Future<void> decideParts(BuildContext context, WidgetRef ref, Doc<TechWorkOrder> order) async {
  final parts = ref.read(partsProvider(order.id)).value?.docs ?? const [];
  final answer = await askDestinations(
    context,
    order.value,
    parts,
    action: TechStrings.save,
    claimed: claimedParts(ref, order.id),
  );
  if (answer == null || answer == ClosureRules.later || !context.mounted) return;
  await attempt(context, () async {
    final now = partsNow(ref, order.id);
    ref.read(workOrderActionsProvider).decide(now.order, now.parts, answer, items: now.items, claimed: now.claimed);
  });
}

Future<void> undecidePart(BuildContext context, WidgetRef ref, String orderId, String id) =>
    attempt(context, () async => ref.read(closureActionsProvider).undecide(partsNow(ref, orderId), id));

Future<void> correctShipment(
  BuildContext context,
  WidgetRef ref,
  String orderId,
  String number,
  TechReturnShipment shipment,
) async {
  final draft = await Navigator.of(context)
      .push(MaterialPageRoute<ReturnDraft>(builder: (context) => ShipmentPage(shipment)));
  if (draft == null || !context.mounted) return;
  await _change(context, ref, orderId, number, shipment, (shipment) => ClosureRules.corrected(shipment, draft));
}

Future<void> receiveRefund(
  BuildContext context,
  WidgetRef ref,
  String orderId,
  String number,
  TechReturnShipment shipment,
) async {
  final draft = await showDialog<RefundDraft>(
    context: context,
    builder: (context) => RefundDialog(
      amount: shipment.refundCents,
      first: shipment.sentOn,
      on: shipment.refundedOn,
      isReceived: shipment.refund == TechRefundState.received,
      fundingKey: shipment.refundFundingKey,
    ),
  );
  if (draft == null || !context.mounted) return;
  await _change(
    context,
    ref,
    orderId,
    number,
    shipment,
    (shipment) => shipment.copyWith(
      refund: TechRefundState.received,
      refundCents: draft.amount,
      refundedOn: draft.on,
      refundFundingKey: draft.fundingKey,
    ),
  );
}

/// Still expected, or none at all.
Future<void> setRefund(
  BuildContext context,
  WidgetRef ref,
  String orderId,
  String number,
  TechReturnShipment shipment,
  TechRefundState refund,
) => _change(
  context,
  ref,
  orderId,
  number,
  shipment,
  (shipment) => shipment.copyWith(refund: refund, refundedOn: null, refundFundingKey: null),
);

Future<void> annulShipment(
  BuildContext context,
  WidgetRef ref,
  String orderId,
  String number,
  TechReturnShipment shipment,
) async {
  final isClosed = ref.read(workOrdersProvider).value?.find(orderId)?.value.status == WoStatus.closed;
  final accepted = await confirm(
    context,
    title: 'Anular esta devolução?',
    body: [
      isClosed ? 'As peças voltam a ficar por decidir.' : 'As peças voltam à reparação.',
      if (_isSeen(ref, orderId, shipment)) 'A Finance já tratou os portes: vai receber um estorno para confirmar.',
    ].join(' '),
    action: 'Anular',
  );
  if (!accepted || !context.mounted) return;
  await attempt(
    context,
    () => ref.read(closureActionsProvider).annul(partsNow(ref, orderId), number, before: shipment),
  );
}

Future<void> _change(
  BuildContext context,
  WidgetRef ref,
  String orderId,
  String number,
  TechReturnShipment before,
  TechReturnShipment Function(TechReturnShipment shipment) change,
) => attempt(
  context,
  () => ref.read(closureActionsProvider).change(partsNow(ref, orderId), number, change, before: before),
);

/// Finance already confirmed or ignored some of its money.
bool _isSeen(WidgetRef ref, String orderId, TechReturnShipment shipment) {
  final events = ref.read(bridgeEventsProvider(orderId)).value;
  return BridgeRules.toldEvents(shipment).any((id) {
    final event = events?.find(id)?.value;
    return event != null && event.status != BridgeEventStatus.pending;
  });
}
