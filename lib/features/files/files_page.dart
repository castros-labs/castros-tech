import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';

/// Photos and PDFs that are not in Google Drive yet (RF-HUB-16).
class FilesPage extends ConsumerWidget {
  const FilesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => UploadsPage(
    title: 'Ficheiros por enviar',
    discardText: (upload) => upload.kind == UploadKind.trash
        ? 'Já saiu da reparação, mas fica no Google Drive.'
        : upload.mimeType == 'application/pdf'
        ? 'Este PDF não fica guardado. Pode criá-lo outra vez na reparação.'
        : 'A fotografia perde-se.',
    onDiscard: ref.read(orderFilesProvider).discard,
  );
}
