import 'dart:isolate';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter/services.dart';

import '../../app/strings.dart';
import '../../application/files/file_repository.dart';
import 'wo_pdf.dart';

/// Draws the PDFs on this phone, without a connection.
class PdfRenderer implements DocumentRenderer {
  const PdfRenderer();

  @override
  Future<Uint8List> render(WoDocument document) async {
    final assets = (
      regular: await rootBundle.load('assets/fonts/Inter-Regular.ttf'),
      semiBold: await rootBundle.load('assets/fonts/Inter-SemiBold.ttf'),
      logo: await rootBundle.loadString('assets/brand/castros-logo-black.svg'),
    );
    final json = document.toJson();
    final texts = (
      category: TechStrings.categories[document.device.category]!,
      clientPhone: document.client.phone == null ? null : TechStrings.phone(document.client.phone!),
      phone: document.issuer.phone == null ? null : TechStrings.phone(document.issuer.phone!),
      issuedOn: PtFormat.date(_dayOf(document.issuedAt)),
    );
    // Away from the screen, which goes on moving.
    return Isolate.run(() => drawWoDocument(WoDocument.fromJson(json), assets, texts));
  }

  static LisbonDate _dayOf(DateTime at) {
    final local = at.toLocal();
    return LisbonDate(local.year, local.month, local.day);
  }
}
