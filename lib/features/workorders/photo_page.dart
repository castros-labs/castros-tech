import 'dart:async';
import 'dart:io';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/strings.dart';
import '../../app/widgets/missing_page.dart';
import '../../application/files/order_files.dart';
import '../../domain/workorders/work_order_rules.dart';

/// The photos of a work order, one at a time and from side to side.
class PhotoPage extends ConsumerStatefulWidget {
  const PhotoPage(this.orderId, this.photoId, {super.key});

  final String orderId;

  /// The first one to show.
  final String photoId;

  @override
  ConsumerState<PhotoPage> createState() => _PhotoPageState();
}

class _PhotoPageState extends ConsumerState<PhotoPage> {
  PageController? _pages;
  int _index = 0;
  bool _isZoomed = false;

  @override
  void dispose() {
    _pages?.dispose();
    super.dispose();
  }

  Future<void> _delete(Doc<TechPhoto> photo) async {
    final confirmed = await confirm(
      context,
      title: 'Apagar a fotografia?',
      body: photo.value.file == null
          ? 'Ainda não foi enviada para o Google Drive: não é possível recuperá-la.'
          : 'Vai para o lixo do Google Drive, onde fica 30 dias.',
      action: 'Apagar',
    );
    if (!confirmed || !mounted) return;
    final isLast = (ref.read(photosProvider(widget.orderId)).value?.docs.length ?? 0) <= 1;
    await ref.read(orderFilesProvider).deletePhoto(widget.orderId, photo);
    if (!mounted) return;
    showMessage(context, 'Fotografia apagada');
    if (isLast) context.pop();
  }

  @override
  Widget build(BuildContext context) => AsyncDocs(
    value: ref.watch(photosProvider(widget.orderId)),
    builder: (context, photos) {
      final docs = photos.docs;
      if (docs.isEmpty) return const MissingPage('Esta fotografia já não existe.');
      if (_pages == null) {
        final found = docs.indexWhere((photo) => photo.id == widget.photoId);
        _pages = PageController(initialPage: _index = found < 0 ? 0 : found);
      }
      final index = _index.clamp(0, docs.length - 1);
      final photo = docs[index];
      final TechPhoto(:kind, :takenAt, :file) = photo.value;
      final waiting = OrderFiles.waitingPhoto(ref.watch(uploadsProvider).value ?? const [], widget.orderId, photo.id);
      return Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          title: Text('${index + 1} de ${docs.length}'),
          actions: [
            PopupMenuButton<TechPhotoKind>(
              icon: const Icon(Icons.sell_outlined),
              tooltip: 'Mudar o tipo',
              initialValue: kind,
              onSelected: (to) => ref.read(orderFilesProvider).setKind(widget.orderId, photo.id, to),
              itemBuilder: (context) => [
                for (final MapEntry(key: kind, value: label) in TechStrings.photoKinds.entries)
                  PopupMenuItem(value: kind, child: Text(label)),
              ],
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline),
              tooltip: 'Apagar',
              onPressed: () => unawaited(_delete(photo)),
            ),
          ],
        ),
        body: PageView.builder(
          controller: _pages,
          physics: _isZoomed ? const NeverScrollableScrollPhysics() : null,
          onPageChanged: (index) => setState(() {
            _index = index;
            _isZoomed = false;
          }),
          itemCount: docs.length,
          itemBuilder: (context, index) => _Photo(
            key: ValueKey(docs[index].id),
            widget.orderId,
            docs[index],
            onZoom: (isZoomed) {
              if (isZoomed != _isZoomed) setState(() => _isZoomed = isZoomed);
            },
          ),
        ),
        bottomNavigationBar: Material(
          color: Theme.of(context).colorScheme.surface,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                [
                  TechStrings.photoKinds[kind]!,
                  PtFormat.date(WorkOrderRules.dayOf(takenAt)),
                  if (file == null) waiting == null ? 'por enviar noutro telemóvel' : uploadState(waiting),
                ].join(' · '),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _Photo extends ConsumerStatefulWidget {
  const _Photo(this.orderId, this.photo, {super.key, required this.onZoom});

  final String orderId;
  final Doc<TechPhoto> photo;
  final ValueChanged<bool> onZoom;

  @override
  ConsumerState<_Photo> createState() => _PhotoState();
}

class _PhotoState extends ConsumerState<_Photo> {
  final _zoom = TransformationController();
  late Future<File?> _file = _load();

  @override
  void didUpdateWidget(_Photo old) {
    super.didUpdateWidget(old);
    // Sent meanwhile by the phone that took it.
    if (old.photo.value.file == null && widget.photo.value.file != null) _file = _load();
  }

  @override
  void dispose() {
    _zoom.dispose();
    super.dispose();
  }

  Future<File?> _load() async {
    final file = await ref.read(orderFilesProvider).photo(widget.orderId, widget.photo);
    if (mounted) ref.invalidate(thumbProvider(widget.photo.id));
    return file;
  }

  static String _failure(Object? error) => switch (error) {
    DriveException(failure: DriveFailure.unauthorized) => 'Falta autorizar o Google Drive.',
    DriveException(failure: DriveFailure.transient) => 'Sem ligação. A fotografia está no Google Drive.',
    DriveException(code: 404) => 'Já não está no Google Drive.',
    null => 'Ainda só está no telemóvel que a tirou.',
    _ => 'Não foi possível abrir a fotografia.',
  };

  Future<void> _retry(Object? error) async {
    if (error is DriveException && error.failure == DriveFailure.unauthorized) {
      await ref.read(driveUploadsProvider).authorize();
    }
    if (!mounted) return;
    setState(() {
      _file = _load();
    });
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _file,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator(color: Colors.white));
      }
      final file = snapshot.data;
      if (file == null) {
        final error = snapshot.error;
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _failure(error),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white),
                ),
                const SizedBox(height: 16),
                FilledButton.tonal(
                  onPressed: () => unawaited(_retry(error)),
                  child: Text(
                    error is DriveException && error.failure == DriveFailure.unauthorized
                        ? 'Autorizar'
                        : 'Tentar novamente',
                  ),
                ),
              ],
            ),
          ),
        );
      }
      return InteractiveViewer(
        transformationController: _zoom,
        maxScale: 6,
        onInteractionEnd: (_) => widget.onZoom(_zoom.value.getMaxScaleOnAxis() > 1.01),
        child: Center(
          child: Image.file(
            file,
            semanticLabel: TechStrings.photoKinds[widget.photo.value.kind],
            errorBuilder: (_, _, _) =>
                const Text('Não foi possível abrir a fotografia.', style: TextStyle(color: Colors.white)),
          ),
        ),
      );
    },
  );
}
