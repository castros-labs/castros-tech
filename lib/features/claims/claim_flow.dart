import 'dart:async';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/parts_now.dart';
import '../../app/providers.dart';
import '../../app/strings.dart';
import '../../app/widgets/feedback.dart';
import '../../app/widgets/refund_dialog.dart';
import '../../application/claims/claim_actions.dart';
import '../../application/files/claim_files.dart';
import '../../domain/bridge/bridge_rules.dart';
import '../../domain/claims/claim_rules.dart';
import '../../domain/parts/closure_rules.dart';
import '../../domain/refusal.dart';
import '../../domain/workorders/work_order_rules.dart';
import 'claim_dialogs.dart';

/// The question may have been open for a while: every change is made on what is stored now.
ClaimNow claimNow(WidgetRef ref, String partId) {
  final claim = ref.read(claimsProvider).value?.find(partId);
  if (claim == null || claim.value.deletedAt != null) throw const RefusedException(Refusal.claimChanged);
  final order = ref.read(workOrdersProvider).value?.find(claim.value.woId);
  if (order == null) throw const RefusedException(Refusal.workOrderChanged);
  return (claim: claim, order: order, events: ref.read(bridgeEventsProvider(order.id)).value);
}

/// [seen] is the claim as the owner saw it.
Future<bool> changeClaim(
  BuildContext context,
  WidgetRef ref,
  Doc<TechClaim> seen,
  FutureOr<void> Function(ClaimActions actions, ClaimNow now) change,
) => attempt(context, () async {
  final now = claimNow(ref, seen.id);
  if (!ClaimRules.isSame(now.claim.value, seen.value)) throw const RefusedException(Refusal.claimChanged);
  await change(ref.read(claimActionsProvider), now);
});

/// Finance already confirmed or ignored one of these: it gets a reversal.
bool isClaimSeen(DocList<BridgeEvent>? events, TechClaim claim, Iterable<ClaimMoney> which) => which.any((money) {
  if (BridgeRules.claimMoney(claim, money) == null) return false;
  final status = events?.find(money.eventId(claim))?.value.status;
  return status != null && status != BridgeEventStatus.pending;
});

/// Asks for a video: the camera or the gallery, and makes the copy that is sent. Null when the owner goes
/// back or it was refused. [onWork] is told when there is something to prepare.
Future<VideoDraft?> pickVideo(BuildContext context, WidgetRef ref, {required VoidCallback onWork}) async {
  final picker = ref.read(photoPickerProvider);
  final files = ref.read(claimFilesProvider);
  final useCamera = await askSource(
    context,
    camera: 'Gravar vídeo',
    gallery: 'Escolher da galeria',
    note: 'Até ${ClaimRules.maxVideoMegabytes} MB. Mostre a avaria e o número de série da peça.',
    cameraIcon: Icons.videocam_outlined,
    galleryIcon: Icons.video_library_outlined,
  );
  if (useCamera == null) return null;
  try {
    final video = useCamera ? await picker.shootVideo() : await picker.chooseVideo();
    if (video == null) return null;
    onWork();
    VideoDraft? draft;
    if (context.mounted) {
      await attempt(context, () async => draft = await files.prepare(video));
    } else {
      await video.delete();
    }
    return draft;
  } on PlatformException {
    if (context.mounted) {
      showMessage(
        context,
        useCamera ? 'Não foi possível abrir a câmara.' : TechStrings.refusal(Refusal.videoUnreadable),
      );
    }
    return null;
  }
}

/// True for the camera. Null when the owner goes back.
Future<bool?> askSource(
  BuildContext context, {
  required String camera,
  required String gallery,
  String? note,
  IconData cameraIcon = Icons.photo_camera_outlined,
  IconData galleryIcon = Icons.photo_library_outlined,
}) => showModalBottomSheet<bool>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: Icon(cameraIcon),
            title: Text(camera),
            subtitle: note == null ? null : Text(note),
            onTap: () => Navigator.pop(context, true),
          ),
          ListTile(leading: Icon(galleryIcon), title: Text(gallery), onTap: () => Navigator.pop(context, false)),
        ],
      ),
    ),
  ),
);

// -------------------------------------------------------------------- steps

Future<void> describeClaim(BuildContext context, WidgetRef ref, Doc<TechClaim> claim) async {
  final text = await showDialog<String>(
    context: context,
    builder: (context) => DescriptionDialog(claim.value.description),
  );
  if (text == null || !context.mounted) return;
  await changeClaim(context, ref, claim, (actions, now) => actions.describe(now, text));
}

Future<void> decideException(
  BuildContext context,
  WidgetRef ref,
  Doc<TechClaim> claim, {
  required bool isAccepted,
}) async {
  final on = await showDialog<LisbonDate>(
    context: context,
    builder: (context) => DayDialog(
      title: isAccepted ? 'Exceção aceite' : 'Exceção recusada',
      label: 'Resposta a',
      first: claim.value.openedOn,
    ),
  );
  if (on == null || !context.mounted) return;
  await changeClaim(
    context,
    ref,
    claim,
    (actions, now) => actions.decideException(now, isAccepted: isAccepted, on: on),
  );
}

Future<void> editRma(BuildContext context, WidgetRef ref, Doc<TechClaim> claim) async {
  final draft = await showDialog<RmaDraft>(context: context, builder: (context) => RmaDialog(claim.value));
  if (draft == null || !context.mounted) return;
  await changeClaim(context, ref, claim, (actions, now) => actions.setRma(now, draft));
}

Future<void> shipClaim(BuildContext context, WidgetRef ref, Doc<TechClaim> claim) async {
  final supplier = ref.read(suppliersProvider).value?.find(claim.value.supplierId)?.value;
  final shipment = await showDialog<TechClaimShipment>(
    context: context,
    builder: (context) => ShipmentDialog(claim.value, carrier: supplier?.defaultCarrier),
  );
  if (shipment == null || !context.mounted) return;
  final isSeen = _isSeen(ref, claim.value, ClaimMoney.ret);
  final done = await changeClaim(context, ref, claim, (actions, now) => actions.ship(now, shipment));
  if (done && isSeen && context.mounted && shipment != claim.value.shipment) _tellReversal(context);
}

Future<void> resolveClaim(BuildContext context, WidgetRef ref, Doc<TechClaim> claim) async {
  final part = ref.read(partsProvider(claim.value.woId)).value?.find(claim.id)?.value;
  final result = await showDialog<ResultDraft>(
    context: context,
    builder: (context) => ResultDialog(claim.value, cost: part == null ? null : part.unitCostCents * part.quantity),
  );
  if (result == null || !context.mounted) return;
  await changeClaim(
    context,
    ref,
    claim,
    (actions, now) => actions.resolve(now, result.status, on: result.on, refund: result.refund),
  );
}

// -------------------------------------------------------------------- refunds

TechClaimRefund? refundOf(TechClaim claim, ClaimMoney which) =>
    which == ClaimMoney.rfd ? claim.partRefund : claim.shippingRefund;

/// The supplier gives the shipping back, and how much.
Future<void> promiseShipping(BuildContext context, WidgetRef ref, Doc<TechClaim> claim) async {
  final cap = ref.read(suppliersProvider).value?.find(claim.value.supplierId)?.value.returnShippingRefundCapCents;
  final amount = await showDialog<Money>(
    context: context,
    builder: (context) => ShippingRefundDialog(
      paid: claim.value.shipment!.shippingCents,
      proposed: ClaimRules.proposedShippingRefund(claim.value, cap),
      cap: cap,
    ),
  );
  if (amount == null || !context.mounted) return;
  await setClaimRefund(
    context,
    ref,
    claim,
    ClaimMoney.retrfd,
    TechClaimRefund(state: TechRefundState.expected, amountCents: amount),
  );
}

Future<void> receiveClaimRefund(BuildContext context, WidgetRef ref, Doc<TechClaim> claim, ClaimMoney which) async {
  final before = refundOf(claim.value, which)!;
  final draft = await showDialog<RefundDraft>(
    context: context,
    builder: (context) => RefundDialog(
      amount: before.amountCents,
      first: claim.value.resolvedOn!,
      on: before.receivedOn,
      isReceived: before.state == TechRefundState.received,
      fundingKey: before.fundingKey,
    ),
  );
  if (draft == null || !context.mounted) return;
  await setClaimRefund(
    context,
    ref,
    claim,
    which,
    TechClaimRefund(
      state: TechRefundState.received,
      amountCents: draft.amount,
      receivedOn: draft.on,
      fundingKey: draft.fundingKey,
    ),
  );
}

/// Null: the question about the shipping is asked again.
Future<void> setClaimRefund(
  BuildContext context,
  WidgetRef ref,
  Doc<TechClaim> claim,
  ClaimMoney which,
  TechClaimRefund? refund,
) async {
  final isSeen = _isSeen(ref, claim.value, which);
  final done = await changeClaim(context, ref, claim, (actions, now) => actions.setRefund(now, which, refund));
  if (done && isSeen && context.mounted && refund != refundOf(claim.value, which)) _tellReversal(context);
}

bool _isSeen(WidgetRef ref, TechClaim claim, ClaimMoney which) =>
    isClaimSeen(ref.read(bridgeEventsProvider(claim.woId)).value, claim, [which]);

void _tellReversal(BuildContext context) => showMessage(context, 'Corrigido. Confirme o estorno na Finance.');

// -------------------------------------------------------------------- replacement

Future<void> receiveReplacement(BuildContext context, WidgetRef ref, Doc<TechClaim> claim) async {
  final order = ref.read(workOrdersProvider).value?.find(claim.value.woId);
  if (order == null) return;
  final draft = await showDialog<ReplacementDraft>(
    context: context,
    builder: (context) => ReplacementDialog(
      first: claim.value.resolvedOn!,
      warranty: ref.read(suppliersProvider).value?.find(claim.value.supplierId)?.value.warranty,
      canUse: order.value.status != WoStatus.closed,
      isDelivered: order.value.deliveredOn != null,
    ),
  );
  if (draft == null || !context.mounted) return;
  final done = await changeClaim(context, ref, claim, (actions, now) {
    final parts = ref.read(partsProvider(now.order.id)).value;
    final part = parts?.find(claim.id);
    if (parts == null || part == null) throw const RefusedException(Refusal.needsConnection);
    if (draft.toStock) {
      actions.stockReplacement(now, part, on: draft.on, items: ref.read(stockProvider).value);
    } else {
      actions.useReplacement(
        now,
        part,
        on: draft.on,
        warranty: draft.warranty,
        stored: parts.find(ClaimRules.replacementId(claim.id))?.value,
      );
    }
  });
  if (done && context.mounted) {
    showMessage(context, draft.toStock ? 'Peça guardada no stock, sem custo' : 'Peça na reparação, sem custo');
  }
}

Future<void> takeBackReplacement(BuildContext context, WidgetRef ref, Doc<TechClaim> claim) async {
  final isInStock = claim.value.replacement?.partId == null;
  final accepted = await confirm(
    context,
    title: 'A peça não chegou?',
    body: isInStock ? 'A peça sai do stock.' : 'A peça sai da reparação.',
    action: 'Não chegou',
  );
  if (!accepted || !context.mounted) return;
  await changeClaim(context, ref, claim, (actions, now) {
    final parts = ref.read(partsProvider(now.order.id)).value;
    actions.takeBackReplacement(
      now,
      parts?.find(claim.id),
      stored: parts?.find(claim.value.replacement?.partId)?.value,
      claimed: claimedParts(ref, now.order.id),
      items: ref.read(stockProvider).value,
    );
  });
}

// -------------------------------------------------------------------- back and out

Future<void> goBack(BuildContext context, WidgetRef ref, Doc<TechClaim> claim) async {
  final status = ClaimRules.previous(claim.value)!;
  final isSeen = isClaimSeen(ref.read(bridgeEventsProvider(claim.value.woId)).value, claim.value, [
    if (claim.value.resolvedOn == null) ClaimMoney.ret else ...[ClaimMoney.rfd, ClaimMoney.retrfd],
  ]);
  final accepted = await confirm(
    context,
    title: 'Voltar a "${TechStrings.claimStatuses[status]}"?',
    body: [
      'O que registou no passo atual é apagado.',
      if (isSeen) 'A Finance já tratou desse dinheiro: vai receber um estorno para confirmar.',
    ].join(' '),
    action: 'Voltar atrás',
  );
  if (!accepted || !context.mounted) return;
  await changeClaim(context, ref, claim, (actions, now) => actions.goBack(now));
}

Future<bool> deleteClaim(BuildContext context, WidgetRef ref, Doc<TechClaim> claim) async {
  final accepted = await confirm(
    context,
    title: 'Eliminar esta reclamação?',
    body: 'Os vídeos e o comprovativo vão para o lixo do Google Drive. A peça fica como estava.',
    action: TechStrings.delete,
  );
  if (!accepted || !context.mounted) return false;
  final files = ref.read(claimFilesProvider);
  final done = await changeClaim(context, ref, claim, (actions, now) async {
    await actions.delete(now);
    // Of a cancelled work order: what happens to the part is to be decided again.
    if (now.order.value.status == WoStatus.closed) {
      ref.read(closureActionsProvider).unclaim(partsNow(ref, now.order.id), claim.id);
    }
  });
  if (done) files.removeAllOf(claim);
  return done;
}

/// Opens a claim and sends its videos. False when it was refused.
Future<bool> openClaim(
  BuildContext context,
  WidgetRef ref,
  Doc<TechWorkOrder> order,
  Doc<TechPart> part,
  ClaimDraft draft,
  List<VideoDraft> videos,
) async {
  final done = await attempt(context, () async {
    final claims = ref.read(claimsProvider).value;
    if (claims == null) throw const RefusedException(Refusal.needsConnection);
    final now = partsNow(ref, order.id);
    final current = now.parts.where((stored) => stored.id == part.id).firstOrNull;
    if (current == null) throw const RefusedException(Refusal.workOrderChanged);
    ref
        .read(claimActionsProvider)
        .open(
          current,
          orderId: order.id,
          draft: draft,
          videoIds: [for (final video in videos) video.id],
          before: claims.find(part.id),
        );
    // Its claim now says what happens to it.
    if (now.order.value.status == WoStatus.closed && ClosureRules.needsDecision(now.order.value)) {
      ref
          .read(workOrderActionsProvider)
          .decide(now.order, now.parts, ClosureRules.later, items: now.items, claimed: {...now.claimed, part.id});
    }
  });
  if (!done) return false;
  final uploads = ref.read(driveUploadsProvider);
  final isWhole = await ref.read(claimFilesProvider).send(part.id, order, videos);
  unawaited(uploads.askOnce());
  if (!isWhole && context.mounted) showMessage(context, TechStrings.videoNotStored);
  return true;
}
