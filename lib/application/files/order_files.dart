import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';

import '../../domain/files/document_rules.dart';
import '../../domain/files/photo_rules.dart';
import '../../domain/workorders/work_order_rules.dart';
import '../workorders/work_order_repository.dart';
import 'file_repository.dart';

/// What the PDFs need besides the work order.
typedef DocumentSources = ({TechDevice? device, TechDocumentSettings? settings});

typedef PhotosAdded = ({int added, int unreadable, bool isFull});

/// A PDF ready to be opened or shared.
typedef MadeDocument = ({File file, String name});

/// Photos and PDFs of a work order: a copy on this phone, their place in Firestore and the file on its
/// way to the owner's Google Drive (RF-TECH-34, 35, 38; RF-HUB-12, 18).
final class OrderFiles {
  OrderFiles(this._repository, this._orders, this._uploads, this._renderer, this._now, {required this._onError});

  static const _photoSide = 1600;
  static const _thumbSide = 320;

  final FileRepository _repository;
  final WorkOrderRepository _orders;
  final DriveUploads _uploads;
  final DocumentRenderer _renderer;
  final DateTime Function() _now;
  final void Function(Object error) _onError;

  /// One change at a time: each one counts the photos that are there.
  Future<void> _turn = Future.value();

  static String _photoTarget(String orderId, String id) => 'workOrders/$orderId/photos/$id';
  static String _documentTarget(String orderId, String id) => 'workOrders/$orderId/documents/$id';
  static String _thumb(String id) => 'thumb-$id.jpg';
  static String _photo(String id) => 'photo-$id.jpg';
  static String _pdf(String id) => 'document-$id.pdf';

  /// Work order, `photos` or `documents`, and the id of the file.
  static ({String orderId, String collection, String id}) _parse(Upload upload) {
    final [_, orderId, collection, id] = upload.target.split('/');
    return (orderId: orderId, collection: collection, id: id);
  }

  static Iterable<Upload> waitingOf(List<Upload> uploads, String orderId) =>
      uploads.where((upload) => upload.kind == UploadKind.upload && upload.target.startsWith('workOrders/$orderId/'));

  static Upload? waitingPhoto(List<Upload> uploads, String orderId, String id) =>
      _waiting(uploads, _photoTarget(orderId, id));
  static Upload? waitingDocument(List<Upload> uploads, String orderId, String id) =>
      _waiting(uploads, _documentTarget(orderId, id));
  static Upload? _waiting(List<Upload> uploads, String target) =>
      uploads.where((upload) => upload.kind == UploadKind.upload && upload.target == target).firstOrNull;

  Future<T> _inTurn<T>(Future<T> Function() change) {
    final result = _turn.then((_) => change());
    _turn = result.then((_) {}, onError: (_) {});
    return result;
  }

  // ------------------------------------------------------------------ photos

  /// Takes the [shots] away from where they are. Each one is stored before the next: an app that
  /// closes halfway keeps those before.
  Future<PhotosAdded> addPhotos(Doc<TechWorkOrder> order, List<File> shots, TechPhotoKind kind) => _inTurn(() async {
    var count = (await _repository.watchPhotos(order.id).first).docs.length;
    final fits = PhotoRules.room(count, adding: shots.length);
    var added = 0;
    var unreadable = 0;
    for (final (index, shot) in shots.indexed) {
      if (index < fits) {
        if (await _addPhoto(order, shot, kind, count: count + 1)) {
          count++;
          added++;
        } else {
          unreadable++;
        }
      }
      if (shot.existsSync()) await shot.delete();
    }
    return (added: added, unreadable: unreadable, isFull: fits < shots.length);
  });

  Future<bool> _addPhoto(Doc<TechWorkOrder> order, File shot, TechPhotoKind kind, {required int count}) async {
    final orderId = order.id;
    final id = _repository.newId();
    final small = File('${shot.path}.small');
    var isStored = false;
    try {
      if (!await shrinkImage(shot, small, maxSide: _thumbSide)) return false;
      await KeptFiles.always.write(_thumb(id), await small.readAsBytes());
      if (!await shrinkImage(shot, small, maxSide: _photoSide)) return false;
      final takenAt = _now();
      // First: the worker throws away a file that nobody waits for.
      _repository.addPhoto(
        orderId,
        id,
        TechPhoto(kind: kind, takenAt: takenAt, schemaVersion: 1),
        count: count,
      );
      isStored = true;
      await _send(
        target: _photoTarget(orderId, id),
        order: order.value,
        place: (number) => PhotoRules.place(number, id, takenAt),
        mimeType: DriveFileRefMimeType.jpeg,
        file: small,
        details: {'takenAt': takenAt.toIso8601String()},
      );
      return true;
    } on FileSystemException {
      if (isStored) _repository.deletePhoto(orderId, id, count: count - 1);
      return false;
    } finally {
      if (small.existsSync()) await small.delete();
    }
  }

  void setKind(String orderId, String id, TechPhotoKind kind) => _repository.setPhotoKind(orderId, id, kind);

  /// One that was sent goes to the trash of the Drive.
  Future<void> deletePhoto(String orderId, Doc<TechPhoto> photo) => _inTurn(() async {
    final stored = (await _repository.watchPhotos(orderId).first).docs;
    if (stored.every((other) => other.id != photo.id)) return;
    _repository.deletePhoto(orderId, photo.id, count: stored.length - 1);
    await _forget(_photoTarget(orderId, photo.id), stored.firstWhere((other) => other.id == photo.id).value.file);
    await _deleteCopies(photo.id);
  });

  Future<File?> thumb(String id) => KeptFiles.always.find(_thumb(id));

  /// The whole photo: from this phone, or from the Drive when it was sent. Throws a [DriveException].
  Future<File?> photo(String orderId, Doc<TechPhoto> photo) async {
    if (await KeptFiles.whilePossible.find(_photo(photo.id)) case final kept?) return kept;
    final waiting = waitingPhoto(await _uploads.watch().first, orderId, photo.id);
    if (waiting != null) {
      final file = await _uploads.fileOf(waiting);
      if (file.existsSync()) return file;
    }
    final driveId = photo.value.file?.fileId;
    if (driveId == null) return null;
    final kept = await KeptFiles.whilePossible.write(_photo(photo.id), await _uploads.download(driveId));
    // Taken with another phone.
    if (await thumb(photo.id) == null) {
      final small = File('${kept.path}.small');
      if (await shrinkImage(kept, small, maxSide: _thumbSide)) {
        await KeptFiles.always.write(_thumb(photo.id), await small.readAsBytes());
        await small.delete();
      }
    }
    return kept;
  }

  // ------------------------------------------------------------------ PDFs

  /// The one that would be made now. Null when it cannot be made yet.
  static WoDocument? model(
    TechDocumentKind kind,
    Doc<TechWorkOrder> order,
    DocumentSources sources, {
    required DateTime at,
  }) => DocumentRules.issue(kind, order.value) != null
      ? null
      : DocumentRules.build(
          kind,
          order.id,
          order.value,
          code: sources.device?.unlockCode,
          settings: sources.settings,
          issuedAt: at,
        );

  static DocumentVersions versions(DocList<TechDocument> stored, TechDocumentKind kind, WoDocument? now) =>
      DocumentRules.versions(
        [for (final doc in stored.docs) (id: doc.id, document: doc.value)],
        kind,
        now == null ? null : DocumentRules.hash(now),
      );

  /// The PDF of what the work order says now: the last version while nothing changed, or a new one.
  /// Null when it cannot be made yet.
  Future<MadeDocument?> document(TechDocumentKind kind, Doc<TechWorkOrder> order, DocumentSources sources) =>
      _inTurn(() async {
        final at = _now();
        final now = model(kind, order, sources, at: at);
        if (now == null) return null;
        final (:id, :latest, :isStale, :next) = versions(await _repository.watchDocuments(order.id).first, kind, now);
        if (id != null && latest != null && !isStale) {
          final name = DocumentRules.place(now.number, kind, latest.version).name;
          if (await KeptFiles.whilePossible.find(_pdf(id)) case final kept?) return (file: kept, name: name);
          final bytes = await _draw(now.copyWith(issuedAt: latest.generatedAt));
          return (file: await KeptFiles.whilePossible.write(_pdf(id), bytes), name: name);
        }
        return _makeDocument(kind, order, now, next);
      });

  Future<MadeDocument> _makeDocument(
    TechDocumentKind kind,
    Doc<TechWorkOrder> order,
    WoDocument model,
    int version,
  ) async {
    final id = _repository.newId();
    final bytes = await _draw(model);
    final kept = await KeptFiles.whilePossible.write(_pdf(id), bytes);
    // Those that still wait for the final number are of no use any more.
    for (final upload in waitingOf(await _uploads.watch().first, order.id)) {
      if (upload.state == UploadState.blocked && _kindOf(upload) == kind) await _uploads.discard(upload);
    }
    _repository.addDocument(
      order.id,
      id,
      TechDocument(
        kind: kind,
        version: version,
        generatedAt: model.issuedAt,
        numberAtGeneration: model.number,
        inputHash: DocumentRules.hash(model),
        schemaVersion: 1,
      ),
    );
    await _send(
      target: _documentTarget(order.id, id),
      order: order.value,
      place: (number) => DocumentRules.place(number, kind, version),
      mimeType: DriveFileRefMimeType.pdf,
      // The queue takes it away.
      file: await kept.copy('${kept.path}.up'),
      details: {'kind': kind.wire},
    );
    return (file: kept, name: DocumentRules.place(model.number, kind, version).name);
  }

  /// Checked against the contract, like everything that is stored.
  Future<Uint8List> _draw(WoDocument model) => _renderer.render(WoDocument.fromJson(model.toJson()));

  static TechDocumentKind? _kindOf(Upload upload) {
    final details = jsonDecode(upload.details) as Map<String, Object?>;
    return TechDocumentKind.values.where((kind) => kind.wire == details['kind']).firstOrNull;
  }

  // ------------------------------------------------------------------ Drive

  /// With a provisional number there is no folder yet: it waits on the phone (RF-HUB-18).
  Future<void> _send({
    required String target,
    required TechWorkOrder order,
    required FilePlace Function(String number) place,
    required DriveFileRefMimeType mimeType,
    required File file,
    required Map<String, Object?> details,
  }) {
    final isBlocked = order.woNumber == null;
    final (:folder, :name) = place(WorkOrderRules.number(order));
    return _uploads.add(
      target: target,
      folder: isBlocked ? '' : folder,
      name: name,
      mimeType: mimeType.wire,
      file: file,
      details: details,
      isBlocked: isBlocked,
    );
  }

  final _releasing = <int>{};
  final _missing = <int>{};

  /// Sends what was waiting for the final number, on the phone that has the files. Called with every
  /// version of the work orders and of the queue.
  void release(
    DocList<TechWorkOrder> orders,
    List<Upload> uploads,
    DocumentSources Function(TechWorkOrder order)? sources,
  ) {
    for (final upload in uploads) {
      if (upload.state != UploadState.blocked || _releasing.contains(upload.id)) continue;
      final (:orderId, :collection, id: _) = _parse(upload);
      final order = orders.find(orderId);
      if (order != null && order.value.woNumber == null) continue;
      final isDocument = collection == 'documents';
      if (order != null && isDocument && sources == null) continue;
      // The server is asked once.
      if (order == null && !_missing.add(upload.id)) continue;
      _releasing.add(upload.id);
      unawaited(
        _release(
          upload,
          order,
          isDocument ? sources : null,
        ).catchError(_onError).whenComplete(() => _releasing.remove(upload.id)),
      );
    }
  }

  Future<void> _release(
    Upload upload,
    Doc<TechWorkOrder>? order,
    DocumentSources Function(TechWorkOrder order)? sources,
  ) async {
    final (:orderId, collection: _, :id) = _parse(upload);
    if (order == null) {
      // Deleted on another device, or created a moment ago.
      if (!await _repository.orderExists(orderId)) {
        await _uploads.discard(upload);
        await _deleteCopies(id);
      }
      return;
    }
    if (sources == null) {
      final details = jsonDecode(upload.details) as Map<String, Object?>;
      final (:folder, :name) = PhotoRules.place(
        order.value.woNumber!,
        id,
        DateTime.parse(details['takenAt']! as String),
      );
      return _uploads.release(upload, folder: folder, name: name);
    }
    // It says the provisional number: made again, and only the new one goes. Cancelled meanwhile, a
    // summary cannot be made and nothing goes.
    await document(_kindOf(upload)!, order, sources(order.value));
    await _uploads.discard(upload);
  }

  /// "Descartar", of something that could not be sent.
  Future<void> discard(Upload upload) async {
    final (:orderId, :collection, :id) = _parse(upload);
    if (upload.kind == UploadKind.trash) return _uploads.discard(upload);
    await _uploads.discard(upload);
    if (collection == 'documents') {
      _repository.deleteDocument(orderId, id);
      return _deleteCopies(id);
    }
    return _inTurn(() async {
      final stored = (await _repository.watchPhotos(orderId).first).docs;
      if (stored.any((photo) => photo.id == id)) _repository.deletePhoto(orderId, id, count: stored.length - 1);
      await _deleteCopies(id);
    });
  }

  /// Deletes a work order created by mistake. Its files go after it, without the owner waiting for them.
  Future<void> deleteOrder(String orderId) async {
    final files = await _orders.delete(orderId);
    unawaited(_forgetAll(orderId, files).catchError(_onError));
  }

  Future<void> _forgetAll(String orderId, List<DeletedFile> files) async {
    for (final upload in waitingOf(await _uploads.watch().first, orderId).toList()) {
      await _uploads.discard(upload);
    }
    for (final (:id, :isPhoto, :file) in files) {
      await _forget(isPhoto ? _photoTarget(orderId, id) : _documentTarget(orderId, id), file);
      await _deleteCopies(id);
    }
  }

  Future<void> _forget(String target, DriveFileRef? file) async {
    await _uploads.discardOf(target);
    if (file != null) await _uploads.trash(target: target, driveId: file.fileId, name: file.name);
  }

  static Future<void> _deleteCopies(String id) async {
    await KeptFiles.always.delete(_thumb(id));
    await KeptFiles.whilePossible.delete(_photo(id));
    await KeptFiles.whilePossible.delete(_pdf(id));
  }
}
