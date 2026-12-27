import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../application/files/claim_files.dart';
import '../../application/files/invoices.dart';

/// Photos, PDFs, invoices and videos that are not in Google Drive yet (RF-HUB-16).
class FilesPage extends ConsumerWidget {
  const FilesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => UploadsPage(
    title: 'Ficheiros por enviar',
    discardText: (upload) => upload.kind == UploadKind.trash
        ? 'Já não é preciso, mas fica no Google Drive.'
        : Invoices.isOne(upload)
        ? 'A fatura perde-se.'
        : ClaimFiles.isOne(upload)
        ? upload.isVideo
              ? 'O vídeo da reclamação perde-se.'
              : 'A fotografia do comprovativo perde-se.'
        : upload.mimeType == 'application/pdf'
        ? 'Este PDF não fica guardado. Pode criá-lo outra vez na reparação.'
        : 'A fotografia perde-se.',
    onDiscard: (upload) => Invoices.isOne(upload)
        ? ref.read(invoicesProvider).discard(upload)
        : ClaimFiles.isOne(upload)
        ? ref.read(claimFilesProvider).discard(upload, ref.read(claimsProvider).value?.find(ClaimFiles.partOf(upload)))
        : ref.read(orderFilesProvider).discard(upload),
  );
}
