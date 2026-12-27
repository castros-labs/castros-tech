import 'dart:async';
import 'dart:io';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';

import '../../domain/files/photo_rules.dart';

/// What photos, PDFs and invoices have in common: the way to the owner's Google Drive and back, and the
/// wait for the final number of the work order (RF-HUB-12, 14, 18).
final class DriveFiles {
  DriveFiles(this._uploads, this._orderExists, {required this.onError});

  final DriveUploads _uploads;

  /// Asked to the server.
  final Future<bool> Function(String orderId) _orderExists;
  final void Function(Object error) onError;

  Future<void> _turn = Future.value();

  /// One change at a time.
  Future<T> inTurn<T>(Future<T> Function() change) {
    final result = _turn.then((_) => change());
    _turn = result.then((_) {}, onError: (_) {});
    return result;
  }

  static Upload? waiting(List<Upload> uploads, String target) =>
      uploads.where((upload) => upload.kind == UploadKind.upload && upload.target == target).firstOrNull;

  /// Takes [file] away from where it is. With a provisional number there is no folder yet: it waits on
  /// the phone.
  Future<void> send({
    required String target,
    required FilePlace place,
    required bool isBlocked,
    required DriveFileRefMimeType mimeType,
    required File file,
    required Map<String, Object?> details,
  }) => _uploads.add(
    target: target,
    folder: isBlocked ? '' : place.folder,
    name: place.name,
    mimeType: mimeType.wire,
    file: file,
    details: details,
    isBlocked: isBlocked,
  );

  /// The copy that is on this phone, or the one in the Drive when it was sent. Null when only another
  /// phone has it. Throws a [DriveException].
  Future<File?> open(String copy, {required String target, required DriveFileRef? sent}) async {
    if (await KeptFiles.whilePossible.find(copy) case final kept?) return kept;
    if (waiting(await _uploads.watch().first, target) case final upload?) {
      final file = await _uploads.fileOf(upload);
      if (file.existsSync()) return file;
    }
    return sent == null ? null : KeptFiles.whilePossible.write(copy, await _uploads.download(sent.fileId));
  }

  /// It is no longer wanted: one that was sent goes to the trash of the Drive.
  Future<void> forget(String target, DriveFileRef? sent) async {
    await _uploads.discardOf(target);
    if (sent != null) await _uploads.trash(target: target, driveId: sent.fileId, name: sent.name);
  }

  final _releasing = <int>{};
  final _missing = <int>{};

  /// Finds what was waiting for the final number, on the phone that has the files. Called with every
  /// version of the work orders and of the queue. [orderOf] is null for what is not of the caller, and
  /// [onNumber] for what cannot be sent yet.
  void release(
    DocList<TechWorkOrder> orders,
    List<Upload> uploads, {
    required String? Function(Upload upload) orderOf,
    required Future<void> Function(Doc<TechWorkOrder> order)? Function(Upload upload) onNumber,
    required Future<void> Function(Upload upload) onOrderGone,
  }) {
    for (final upload in uploads) {
      if (upload.state != UploadState.blocked || _releasing.contains(upload.id)) continue;
      final orderId = orderOf(upload);
      if (orderId == null) continue;
      final Future<void> Function() step;
      if (orders.find(orderId) case final order?) {
        final send = onNumber(upload);
        if (order.value.woNumber == null || send == null) continue;
        step = () => send(order);
      } else {
        // Deleted on another device, or created a moment ago: the server is asked once.
        if (!_missing.add(upload.id)) continue;
        step = () async {
          if (await _orderExists(orderId)) return;
          await _uploads.discard(upload);
          await onOrderGone(upload);
        };
      }
      _releasing.add(upload.id);
      unawaited(step().catchError(onError).whenComplete(() => _releasing.remove(upload.id)));
    }
  }
}
