import 'dart:async';
import 'dart:io';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/strings.dart';
import '../../app/widgets/contact_buttons.dart';
import '../../app/widgets/feedback.dart';
import '../../app/widgets/section_title.dart';
import '../../application/files/claim_files.dart';
import '../../domain/claims/claim_rules.dart';
import '../../domain/refusal.dart';
import '../../domain/workorders/work_order_rules.dart';
import 'claim_flow.dart';

/// "12 MB".
String megabytes(int bytes) => bytes < 1024 * 1024 ? 'Menos de 1 MB' : '${bytes ~/ (1024 * 1024)} MB';

/// The videos that the supplier sees (RF-TECH-80, RF-HUB-40).
class ClaimFilesSection extends ConsumerStatefulWidget {
  const ClaimFilesSection(this.claim, this.order, {super.key});

  final Doc<TechClaim> claim;
  final Doc<TechWorkOrder> order;

  @override
  ConsumerState<ClaimFilesSection> createState() => _ClaimFilesSectionState();
}

class _ClaimFilesSectionState extends ConsumerState<ClaimFilesSection> {
  static const _mime = 'video/mp4';

  bool _isAdding = false;
  bool _isPreparing = false;

  String _name(TechClaimFile video, String id) =>
      ClaimRules.videoPlace(WorkOrderRules.number(widget.order.value), id, video.addedAt).name;

  Future<void> _add() async {
    final claims = ref.read(claimsProvider).value?.docs ?? const [];
    if (ClaimRules.videoRoom(ClaimRules.videosOf(claims, widget.order.id)) == 0) {
      return showMessage(context, TechStrings.videosFull);
    }
    final files = ref.read(claimFilesProvider);
    final uploads = ref.read(driveUploadsProvider);
    setState(() => _isAdding = true);
    try {
      final draft = await pickVideo(
        context,
        ref,
        onWork: () {
          if (mounted) setState(() => _isPreparing = true);
        },
      );
      if (draft == null) return;
      final isKept = await files.addVideo(widget.claim, widget.order, draft);
      unawaited(uploads.askOnce());
      if (!isKept && mounted) showMessage(context, TechStrings.videoNotStored);
    } finally {
      if (mounted) setState(() => _isAdding = _isPreparing = false);
    }
  }

  /// From this phone while it waits, and in the Drive after that.
  Future<void> _open(String id, TechClaimFile video) async {
    final file = await ref.read(claimFilesProvider).video(widget.claim.id, id);
    if (!mounted) return;
    if (file != null) {
      if (!await viewFile(file, name: _name(video, id), mimeType: _mime) && mounted) {
        showMessage(context, 'Nenhuma app deste telemóvel abre o vídeo.');
      }
    } else if (video.file case final sent?) {
      await openOutside(context, Uri.https('drive.google.com', '/file/d/${sent.fileId}/view'));
    } else {
      showMessage(context, 'O vídeo ainda está no telemóvel que o juntou.');
    }
  }

  Future<void> _share(String id, TechClaimFile video) async {
    final file = await ref.read(claimFilesProvider).video(widget.claim.id, id);
    if (!mounted) return;
    if (file == null) return showMessage(context, 'Já foi enviado: abra-o no Google Drive e partilhe de lá.');
    if (!await shareFile(file, name: _name(video, id), mimeType: _mime) && mounted) {
      showMessage(context, 'Não foi possível partilhar.');
    }
  }

  Future<void> _remove(String id) async {
    final files = ref.read(claimFilesProvider);
    final accepted = await confirm(
      context,
      title: 'Tirar este vídeo?',
      body: 'Se já foi enviado, vai para o lixo do Google Drive.',
      action: 'Tirar',
    );
    if (accepted) await files.removeVideo(widget.claim, id);
  }

  @override
  Widget build(BuildContext context) {
    final uploads = ref.watch(uploadsProvider).value ?? const [];
    final onTheWay = ref.watch(videosOnTheWayProvider).value ?? const {};
    final wifiOnly = ref.watch(driveUploadsProvider).videosWifiOnly;
    final videos = [...widget.claim.value.videos.entries]..sort((a, b) => a.value.addedAt.compareTo(b.value.addedAt));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(videos.length == 1 ? 'Vídeo da avaria' : 'Vídeos da avaria'),
        for (final (index, MapEntry(key: id, value: video)) in videos.indexed)
          Builder(
            builder: (context) {
              final waiting = ClaimFiles.waitingVideo(uploads, widget.claim.id, id);
              return ListTile(
                leading: const Icon(Icons.videocam_outlined),
                title: Text('Vídeo ${index + 1} · ${PtFormat.date(WorkOrderRules.dayOf(video.addedAt))}'),
                subtitle: Text(
                  video.file != null
                      ? 'No Google Drive'
                      : waiting == null
                      ? onTheWay.contains(id)
                            ? 'A preparar o envio…'
                            : 'Por enviar noutro telemóvel'
                      : '${megabytes(waiting.sizeBytes)}. ${uploadState(waiting, wifiOnly: wifiOnly)}',
                ),
                onTap: () => unawaited(_open(id, video)),
                trailing: waiting == null && videos.length == 1
                    ? null
                    : PopupMenuButton<void>(
                        tooltip: 'Opções do vídeo ${index + 1}',
                        itemBuilder: (_) => [
                          if (waiting != null)
                            PopupMenuItem(
                              onTap: () => unawaited(_share(id, video)),
                              child: const Text('Partilhar com o fornecedor'),
                            ),
                          // The supplier needs one.
                          if (videos.length > 1)
                            PopupMenuItem(onTap: () => unawaited(_remove(id)), child: const Text('Tirar vídeo')),
                        ],
                      ),
              );
            },
          ),
        if (videos.isEmpty)
          const Padding(padding: EdgeInsets.fromLTRB(16, 4, 16, 0), child: Text('Falta o vídeo da avaria.')),
        if (_isPreparing) const LinearProgressIndicator(),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: _isAdding ? null : () => unawaited(_add()),
              icon: const Icon(Icons.video_call_outlined),
              label: Text(videos.isEmpty ? 'Juntar vídeo' : 'Juntar outro vídeo'),
            ),
          ),
        ),
      ],
    );
  }
}

/// The photo of the proof of shipment.
class ClaimProofTile extends ConsumerStatefulWidget {
  const ClaimProofTile(this.claim, {super.key});

  final Doc<TechClaim> claim;

  @override
  ConsumerState<ClaimProofTile> createState() => _ClaimProofTileState();
}

class _ClaimProofTileState extends ConsumerState<ClaimProofTile> {
  bool _isBusy = false;

  Future<void> _run(Future<void> Function() change) async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      await change();
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _set() => _run(() async {
    final picker = ref.read(photoPickerProvider);
    final files = ref.read(claimFilesProvider);
    final uploads = ref.read(driveUploadsProvider);
    final order = ref.read(workOrdersProvider).value?.find(widget.claim.value.woId);
    final useCamera = await askSource(context, camera: 'Tirar fotografia', gallery: 'Escolher da galeria');
    if (useCamera == null || order == null) return;
    final File? photo;
    try {
      photo = useCamera ? await picker.shootPage() : (await picker.choose(max: 1)).firstOrNull;
    } on PlatformException {
      if (mounted) {
        showMessage(
          context,
          useCamera ? 'Não foi possível abrir a câmara.' : TechStrings.refusal(Refusal.fileUnreadable),
        );
      }
      return;
    }
    if (photo == null) return;
    final isKept = await files.setProof(widget.claim, order, photo);
    unawaited(uploads.askOnce());
    if (!isKept && mounted) showMessage(context, TechStrings.refusal(Refusal.fileUnreadable));
  });

  Future<void> _open(TechClaimFile proof) => _run(() async {
    try {
      final file = await ref.read(claimFilesProvider).proof(widget.claim.id, proof);
      if (!mounted) return;
      if (file == null) return showMessage(context, 'A fotografia ainda está no telemóvel que a tirou.');
      if (!await viewFile(file, name: 'Comprovativo de envio.jpg', mimeType: 'image/jpeg') && mounted) {
        showMessage(context, 'Nenhuma app deste telemóvel abre a fotografia.');
      }
    } on DriveException catch (error) {
      if (mounted) showMessage(context, driveFailure(error, 'a fotografia'));
    }
  });

  Future<void> _remove() async {
    final files = ref.read(claimFilesProvider);
    final accepted = await confirm(
      context,
      title: 'Tirar o comprovativo?',
      body: 'Se já foi enviado, vai para o lixo do Google Drive.',
      action: 'Tirar',
    );
    if (accepted) await files.removeProof(widget.claim);
  }

  @override
  Widget build(BuildContext context) {
    final proof = widget.claim.value.proof;
    if (proof == null) {
      return ListTile(
        enabled: !_isBusy,
        leading: const Icon(Icons.add_a_photo_outlined),
        title: const Text('Juntar comprovativo de envio'),
        onTap: () => unawaited(_set()),
      );
    }
    final waiting = ClaimFiles.waitingProof(ref.watch(uploadsProvider).value ?? const [], widget.claim.id, proof);
    return ListTile(
      enabled: !_isBusy,
      leading: const Icon(Icons.receipt_long_outlined),
      title: const Text('Comprovativo de envio'),
      subtitle: Text(
        proof.file != null
            ? 'No Google Drive'
            : waiting == null
            ? 'Por enviar noutro telemóvel'
            : uploadState(waiting),
      ),
      onTap: () => unawaited(_open(proof)),
      trailing: PopupMenuButton<void>(
        tooltip: 'Opções do comprovativo',
        itemBuilder: (_) => [
          PopupMenuItem(onTap: () => unawaited(_set()), child: const Text('Trocar fotografia')),
          PopupMenuItem(onTap: () => unawaited(_remove()), child: const Text('Tirar comprovativo')),
        ],
      ),
    );
  }
}
