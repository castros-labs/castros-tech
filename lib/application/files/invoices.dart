import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';

import '../../domain/files/invoice_rules.dart';
import '../../domain/refusal.dart';
import 'drive_files.dart';
import 'invoice_repository.dart';

/// A PDF that is ready on this phone, of a purchase that may not be stored yet. [pages] is null for a
/// PDF that the owner chose.
typedef InvoiceDraft = ({String id, int? pages});

/// Invoices of the suppliers: always a PDF, on its way to the owner's Google Drive (RF-TECH-19). They
/// are never shown to the client, and nothing in them is read.
final class Invoices {
  Invoices(this._repository, this._uploads, this._now, this._files);

  final InvoiceRepository _repository;
  final DriveUploads _uploads;
  final DateTime Function() _now;
  final DriveFiles _files;

  static const _folder = 'invoices/';

  static String _target(String id) => '$_folder$id';
  static String _copy(String id) => 'invoice-$id.pdf';

  static bool isOne(Upload upload) => upload.target.startsWith(_folder);
  static String _idOf(Upload upload) => upload.target.substring(_folder.length);

  static Upload? waiting(List<Upload> uploads, String id) => DriveFiles.waiting(uploads, _target(id));

  /// Paper, a photo for each page. Takes the [photos] away from where they are.
  Future<InvoiceDraft> fromPhotos(List<File> photos) async {
    try {
      final pdf = await pdfOfPhotos(photos);
      if (pdf == null) throw const RefusedException(Refusal.fileUnreadable);
      return await _draft(pdf, pages: photos.length);
    } finally {
      for (final photo in photos) {
        if (photo.existsSync()) await photo.delete();
      }
    }
  }

  /// A PDF stays as it is; an image becomes one. Takes [file] away from where it is.
  Future<InvoiceDraft> fromFile(File file) async {
    try {
      // By its content: the name and the type come from the app that gave the file.
      final start = await file.openRead(0, 5).expand((bytes) => bytes).toList();
      if (latin1.decode(start) != '%PDF-') return await fromPhotos([file]);
      if (await file.length() > DriveClient.maxBytes) throw const RefusedException(Refusal.fileTooBig);
      return await _draft(await file.readAsBytes());
    } on FileSystemException {
      throw const RefusedException(Refusal.fileUnreadable);
    } finally {
      if (file.existsSync()) await file.delete();
    }
  }

  Future<InvoiceDraft> _draft(Uint8List pdf, {int? pages}) async {
    final id = _repository.newId();
    await KeptFiles.whilePossible.write(_copy(id), pdf);
    return (id: id, pages: pages);
  }

  /// It was not wanted after all.
  Future<void> drop(InvoiceDraft draft) => KeptFiles.whilePossible.delete(_copy(draft.id));

  Future<void> dropAll(List<InvoiceDraft> drafts) => Future.wait(drafts.map(drop));

  /// Null when Android needed the space.
  Future<File?> openDraft(InvoiceDraft draft) => KeptFiles.whilePossible.find(_copy(draft.id));

  /// False when one of the [drafts] could not be stored.
  Future<bool> add(Purchase purchase, List<InvoiceDraft> drafts) async {
    var isWhole = true;
    for (final draft in drafts) {
      isWhole = await _add(purchase, draft.id) && isWhole;
    }
    return isWhole;
  }

  Future<bool> _add(Purchase purchase, String id) async {
    final kept = await KeptFiles.whilePossible.find(_copy(id));
    if (kept == null) return false;
    // First: the worker throws away a file that nobody waits for.
    _repository.add(id, purchase.invoice(_now()));
    try {
      await _files.send(
        target: _target(id),
        place: purchase.place(id),
        isBlocked: !purchase.isNumbered,
        mimeType: DriveFileRefMimeType.pdf,
        // The queue takes it away.
        file: await kept.copy('${kept.path}.up'),
        details: {
          if (purchase.owner.of == InvoiceOf.order) 'woId': purchase.owner.id,
          'boughtOn': '${purchase.boughtOn}',
        },
      );
      return true;
    } on FileSystemException {
      _repository.delete(id);
      await KeptFiles.whilePossible.delete(_copy(id));
      return false;
    }
  }

  /// Null when only another phone has it. Throws a [DriveException].
  Future<File?> open(Doc<TechInvoice> invoice) =>
      _files.open(_copy(invoice.id), target: _target(invoice.id), sent: invoice.value.file);

  Future<void> remove(Doc<TechInvoice> invoice) async {
    _repository.delete(invoice.id);
    await _files.forget(_target(invoice.id), invoice.value.file);
    await KeptFiles.whilePossible.delete(_copy(invoice.id));
  }

  /// A lot or an expense that is no more. The owner does not wait for it.
  void removeAllOf(Purchase purchase) => _later(() async {
    for (final invoice in (await _repository.watch(purchase.owner).first).docs) {
      if (purchase.has(invoice.value)) await remove(invoice);
    }
  });

  /// The purchase of a part was annulled. The owner does not wait for it.
  void partAnnulled(String orderId, String partId) => _later(() async {
    final stored = await _repository.watch((of: InvoiceOf.order, id: orderId)).first;
    final (:trash, :keep) = InvoiceRules.afterAnnul([
      for (final Doc(:id, :value) in stored.docs) (id: id, partIds: value.partIds ?? const []),
    ], partId);
    for (final id in keep.keys) {
      _repository.removePart(id, partId);
    }
    for (final id in trash) {
      await remove(stored.find(id)!);
    }
  });

  void _later(Future<void> Function() change) => unawaited(_files.inTurn(change).catchError(_files.onError));

  /// Sends what was waiting for the final number of its work order.
  void release(DocList<TechWorkOrder> orders, List<Upload> uploads) => _files.release(
    orders,
    uploads,
    orderOf: (upload) => isOne(upload) ? _details(upload)['woId'] as String? : null,
    onNumber: (upload) => (order) {
      final (:folder, :name) = InvoiceRules.place(
        InvoiceOf.order,
        _idOf(upload),
        LisbonDate.parse(_details(upload)['boughtOn']! as String),
        number: order.value.woNumber,
      );
      return _uploads.release(upload, folder: folder, name: name);
    },
    onOrderGone: _discarded,
  );

  static Map<String, Object?> _details(Upload upload) => jsonDecode(upload.details) as Map<String, Object?>;

  /// "Descartar", of something that could not be sent.
  Future<void> discard(Upload upload) async {
    await _uploads.discard(upload);
    if (upload.kind == UploadKind.upload) await _discarded(upload);
  }

  Future<void> _discarded(Upload upload) async {
    _repository.delete(_idOf(upload));
    await KeptFiles.whilePossible.delete(_copy(_idOf(upload)));
  }
}
