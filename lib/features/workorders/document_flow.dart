import 'dart:io';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../application/files/order_files.dart';
import '../../domain/files/document_rules.dart';

enum DocumentUse { create, view, share }

/// Makes the PDF [kind] of the work order when it is new or something changed, and gives it to [use].
Future<void> useDocument(
  BuildContext context,
  WidgetRef ref,
  Doc<TechWorkOrder> asked,
  TechDocumentKind kind,
  DocumentUse use,
) async {
  final files = ref.read(orderFilesProvider);
  final uploads = ref.read(driveUploadsProvider);
  // The question may have been open for a while.
  final order = ref.read(workOrdersProvider).value?.find(asked.id) ?? asked;
  String? message;
  MadeDocument? made;
  try {
    made = await files.document(kind, order, ref.read(documentSourcesProvider(order.value.deviceId)));
    if (made == null) return;
    final (:file, :name) = made;
    const type = 'application/pdf';
    message = switch (use) {
      DocumentUse.create => null,
      DocumentUse.view when !await viewFile(file, name: name, mimeType: type) =>
        'Nenhuma app deste telemóvel abre PDF.',
      DocumentUse.share when !await shareFile(file, name: name, mimeType: type) => 'Não foi possível partilhar.',
      _ => null,
    };
  } on FileSystemException {
    message = 'Não foi possível guardar o PDF neste telemóvel.';
  }
  if (message != null && context.mounted) showMessage(context, message);
  // Google's window would come up over the app that was opened.
  if (made != null && use == DocumentUse.create) await uploads.askOnce();
}

/// Right after the delivery.
Future<void> offerSummary(BuildContext context, WidgetRef ref, String orderId) async {
  final order = ref.read(workOrdersProvider).value?.find(orderId);
  if (order == null || DocumentRules.issue(TechDocumentKind.serviceSummary, order.value) != null) return;
  final isWanted = await confirm(
    context,
    title: 'Enviar o resumo ao cliente?',
    body: 'Um PDF com o que foi feito, os valores e a garantia. Também o pode criar depois, em Documentos.',
    action: 'Partilhar',
    dismiss: 'Agora não',
  );
  if (isWanted && context.mounted) {
    await useDocument(context, ref, order, TechDocumentKind.serviceSummary, DocumentUse.share);
  }
}
