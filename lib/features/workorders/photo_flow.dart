import 'dart:async';
import 'dart:io';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/strings.dart';
import '../../application/files/order_files.dart';
import '../../domain/files/photo_rules.dart';

typedef PhotoRequest = ({TechPhotoKind kind, bool useCamera});

/// What the photos will show, and where they come from.
Future<PhotoRequest?> askPhotoRequest(BuildContext context, TechPhotoKind suggested) =>
    showModalBottomSheet<PhotoRequest>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => _PhotoSheet(suggested),
    );

class _PhotoSheet extends StatefulWidget {
  const _PhotoSheet(this.suggested);

  final TechPhotoKind suggested;

  @override
  State<_PhotoSheet> createState() => _PhotoSheetState();
}

class _PhotoSheetState extends State<_PhotoSheet> {
  late TechPhotoKind _kind = widget.suggested;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final MapEntry(key: kind, value: label) in TechStrings.photoKinds.entries)
                  ChoiceChip(
                    label: Text(label),
                    selected: kind == _kind,
                    onSelected: (_) => setState(() => _kind = kind),
                  ),
              ],
            ),
          ),
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('Tirar fotografias'),
            subtitle: const Text('A câmara volta a abrir até carregar em voltar.'),
            onTap: () => Navigator.pop(context, (kind: _kind, useCamera: true)),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Escolher da galeria'),
            onTap: () => Navigator.pop(context, (kind: _kind, useCamera: false)),
          ),
        ],
      ),
    ),
  );
}

/// Adds photos to [order], which has [count]. [onWork] is told when the first one starts to be stored.
Future<void> addPhotos(
  BuildContext context,
  WidgetRef ref,
  Doc<TechWorkOrder> order,
  PhotoRequest request, {
  required int count,
  required VoidCallback onWork,
}) async {
  final picker = ref.read(photoPickerProvider);
  final files = ref.read(orderFilesProvider);
  final uploads = ref.read(driveUploadsProvider);
  final kind = request.kind;
  final adding = <Future<PhotosAdded>>[];
  void add(List<File> shots) {
    onWork();
    adding.add(files.addPhotos(order, shots, kind));
  }

  String? failure;
  try {
    if (request.useCamera) {
      // Each one is stored while the next is taken.
      for (var room = PhotoRules.max - count; room > 0; room--) {
        final shot = await picker.shoot(order.id, kind);
        if (shot == null) break;
        add([shot]);
      }
    } else {
      final chosen = await picker.choose(max: PhotoRules.max - count);
      if (chosen.isNotEmpty) add(chosen);
    }
  } on PlatformException {
    failure = request.useCamera ? 'Não foi possível abrir a câmara.' : 'Não foi possível abrir a galeria.';
  }
  final results = await Future.wait(adding);
  final unreadable = results.fold(0, (sum, result) => sum + result.unreadable);
  final message = unreadable > 0
      ? unreadable == 1
            ? 'Não foi possível guardar 1 fotografia.'
            : 'Não foi possível guardar $unreadable fotografias.'
      : results.any((result) => result.isFull)
      ? TechStrings.photosFull
      : failure;
  if (message != null && context.mounted) showMessage(context, message);
  if (results.any((result) => result.added > 0)) await uploads.askOnce();
}
