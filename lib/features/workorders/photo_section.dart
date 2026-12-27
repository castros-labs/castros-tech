import 'dart:async';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/routes.dart';
import '../../app/strings.dart';
import '../../app/widgets/section_title.dart';
import '../../application/files/order_files.dart';
import '../../domain/files/photo_rules.dart';
import 'photo_flow.dart';

/// Photos of a work order (RF-TECH-34).
class PhotoSection extends ConsumerStatefulWidget {
  const PhotoSection(this.order, {super.key});

  final Doc<TechWorkOrder> order;

  @override
  ConsumerState<PhotoSection> createState() => _PhotoSectionState();
}

class _PhotoSectionState extends ConsumerState<PhotoSection> {
  static const _side = 96.0;

  bool _isAdding = false;
  bool _isStoring = false;

  Future<void> _add(int count) async {
    if (count >= PhotoRules.max) return showMessage(context, TechStrings.photosFull);
    final request = await askPhotoRequest(context, PhotoRules.suggested(widget.order.value.status));
    if (request == null || !mounted) return;
    setState(() => _isAdding = true);
    try {
      await addPhotos(
        context,
        ref,
        widget.order,
        request,
        count: count,
        onWork: () {
          if (mounted && !_isStoring) setState(() => _isStoring = true);
        },
      );
    } finally {
      if (mounted) setState(() => _isAdding = _isStoring = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final photos = ref.watch(photosProvider(widget.order.id)).value?.docs;
    final uploads = ref.watch(uploadsProvider).value ?? const [];
    final count = photos?.length ?? widget.order.value.photoCount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(count == 0 ? 'Fotografias' : 'Fotografias · $count de ${PhotoRules.max}'),
        if (photos != null && photos.isNotEmpty)
          SizedBox(
            height: _side + 16,
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              scrollDirection: Axis.horizontal,
              itemCount: photos.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final photo = photos[index];
                return _Thumb(
                  key: ValueKey(photo.id),
                  photo,
                  waiting: OrderFiles.waitingPhoto(uploads, widget.order.id, photo.id),
                  onTap: () => context.push(Routes.photo(widget.order.id, photo.id)),
                );
              },
            ),
          ),
        if (_isStoring) const LinearProgressIndicator(),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: _isAdding || photos == null ? null : () => unawaited(_add(count)),
              icon: const Icon(Icons.add_a_photo_outlined),
              label: const Text('Adicionar fotografias'),
            ),
          ),
        ),
      ],
    );
  }
}

class _Thumb extends ConsumerWidget {
  const _Thumb(this.photo, {super.key, required this.waiting, required this.onTap});

  final Doc<TechPhoto> photo;
  final Upload? waiting;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const side = _PhotoSectionState._side;
    final scheme = Theme.of(context).colorScheme;
    final file = ref.watch(thumbProvider(photo.id)).value;
    final isSent = photo.value.file != null;
    final isFailed = waiting?.state == UploadState.failed;
    return Semantics(
      button: true,
      image: true,
      label: [TechStrings.photoKinds[photo.value.kind]!, if (!isSent) 'por enviar'].join(', '),
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox.square(
            dimension: side,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(
                  color: scheme.surfaceContainerHighest,
                  // Taken with another phone: it comes when the photo is opened.
                  child: file == null
                      ? Icon(Icons.image_outlined, color: scheme.onSurfaceVariant)
                      : Image.file(
                          file,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const Icon(Icons.image_outlined),
                        ),
                ),
                if (!isSent)
                  Align(
                    alignment: Alignment.bottomRight,
                    child: Container(
                      margin: const EdgeInsets.all(4),
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(color: scheme.surface, shape: BoxShape.circle),
                      child: Icon(
                        isFailed ? Icons.sync_problem : Icons.cloud_upload_outlined,
                        size: 16,
                        color: isFailed ? scheme.error : scheme.onSurface,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
