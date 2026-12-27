import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';

import '../../domain/claims/claim_rules.dart';
import '../../domain/refusal.dart';
import '../../domain/workorders/work_order_rules.dart';
import '../claims/claim_repository.dart';
import 'drive_files.dart';

/// A video that is ready on this phone, of a claim that may not be stored yet.
typedef VideoDraft = ({String id, int bytes});

/// Videos and proofs of shipment of the claims, on their way to the owner's Google Drive (RF-TECH-80,
/// 83; RF-HUB-40).
final class ClaimFiles {
  ClaimFiles(this._repository, this._uploads, this._now, this._files);

  final ClaimRepository _repository;
  final DriveUploads _uploads;
  final DateTime Function() _now;
  final DriveFiles _files;

  static const _folder = 'claims/';
  static const _draftPrefix = 'claim-draft-';
  static const _proofSide = 1600;

  static String _videoTarget(String partId, String id) => '$_folder$partId/videos/$id';

  /// A new proof has another target: the one before never takes its place.
  static String _proofTarget(String partId, DateTime addedAt) =>
      '$_folder$partId/proof/${addedAt.millisecondsSinceEpoch}';
  static String _draft(String id) => '$_draftPrefix$id.mp4';
  static String _proofCopy(String partId, DateTime addedAt) =>
      'claim-proof-$partId-${addedAt.millisecondsSinceEpoch}.jpg';

  static bool isOne(Upload upload) => upload.target.startsWith(_folder);
  static ({String partId, bool isVideo, String id}) _parse(Upload upload) {
    final [_, partId, field, id] = upload.target.split('/');
    return (partId: partId, isVideo: field == 'videos', id: id);
  }

  static Upload? waitingVideo(List<Upload> uploads, String partId, String id) =>
      DriveFiles.waiting(uploads, _videoTarget(partId, id));
  static Upload? waitingProof(List<Upload> uploads, String partId, TechClaimFile proof) =>
      DriveFiles.waiting(uploads, _proofTarget(partId, proof.addedAt));

  // ------------------------------------------------------------------ videos

  final _onTheWay = <String>{};
  final _onTheWayChanges = StreamController<Set<String>>.broadcast();

  /// The videos that are being put in the queue: a big one takes some seconds.
  Stream<Set<String>> watchOnTheWay() async* {
    yield {..._onTheWay};
    yield* _onTheWayChanges.stream;
  }

  void _setOnTheWay(Iterable<String> ids, {required bool isOn}) {
    isOn ? _onTheWay.addAll(ids) : _onTheWay.removeAll(ids);
    _onTheWayChanges.add({..._onTheWay});
  }

  late final Future<void> _leftovers = KeptFiles.whilePossible.deleteAll(_draftPrefix);

  /// Left by a form that Android closed. Only once: later the drafts are of someone.
  Future<void> dropLeftovers() => _leftovers;

  /// The same picture and sound, without the place where it was made. Takes [video] away from where it is.
  Future<VideoDraft> prepare(File video) async {
    final clean = File('${video.path}.clean');
    await _leftovers;
    try {
      if (await video.length() > ClaimRules.maxVideoBytes) throw const RefusedException(Refusal.videoTooBig);
      if (!await copyVideo(video, clean)) throw const RefusedException(Refusal.videoUnreadable);
      final bytes = await clean.length();
      if (bytes > ClaimRules.maxVideoBytes) throw const RefusedException(Refusal.videoTooBig);
      final id = _repository.newFileId();
      await KeptFiles.whilePossible.take(_draft(id), clean);
      return (id: id, bytes: bytes);
    } on FileSystemException {
      throw const RefusedException(Refusal.videoUnreadable);
    } finally {
      for (final file in [video, clean]) {
        if (file.existsSync()) await file.delete();
      }
    }
  }

  /// It was not wanted after all.
  Future<void> drop(VideoDraft draft) => KeptFiles.whilePossible.delete(_draft(draft.id));

  Future<File?> openDraft(VideoDraft draft) => KeptFiles.whilePossible.find(_draft(draft.id));

  /// Those that are already in the claim. False when one of them could not be kept.
  Future<bool> send(String partId, Doc<TechWorkOrder> order, List<VideoDraft> drafts) async {
    var isWhole = true;
    _setOnTheWay([for (final draft in drafts) draft.id], isOn: true);
    for (final draft in drafts) {
      isWhole = await _sendVideo(partId, order, draft) && isWhole;
    }
    return isWhole;
  }

  Future<bool> _sendVideo(String partId, Doc<TechWorkOrder> order, VideoDraft draft) async {
    try {
      final kept = await openDraft(draft);
      if (kept == null) throw const FileSystemException('gone');
      final at = _now();
      await _files.send(
        target: _videoTarget(partId, draft.id),
        place: ClaimRules.videoPlace(WorkOrderRules.number(order.value), draft.id, at),
        isBlocked: order.value.woNumber == null,
        mimeType: DriveFileRefMimeType.mp4,
        file: kept,
        details: {'woId': order.id, 'addedAt': at.toIso8601String()},
      );
      return true;
    } on FileSystemException {
      _repository.setVideo(partId, draft.id, null);
      await drop(draft);
      return false;
    } finally {
      _setOnTheWay([draft.id], isOn: false);
    }
  }

  Future<bool> addVideo(Doc<TechClaim> claim, Doc<TechWorkOrder> order, VideoDraft draft) {
    _setOnTheWay([draft.id], isOn: true);
    // First: the worker throws away a file that nobody waits for.
    _repository.setVideo(claim.id, draft.id, TechClaimFile(addedAt: _now()));
    return _sendVideo(claim.id, order, draft);
  }

  /// Null when it is not on this phone: it is in the Drive, or on the phone that added it.
  Future<File?> video(String partId, String id) async {
    final upload = waitingVideo(await _uploads.watch().first, partId, id);
    if (upload == null) return null;
    final file = await _uploads.fileOf(upload);
    return file.existsSync() ? file : null;
  }

  Future<void> removeVideo(Doc<TechClaim> claim, String id) async {
    _repository.setVideo(claim.id, id, null);
    await _files.forget(_videoTarget(claim.id, id), claim.value.videos[id]?.file);
  }

  // ------------------------------------------------------------------ proof of shipment

  /// In the place of the one before. Takes [photo] away from where it is. False when it is not an image.
  Future<bool> setProof(Doc<TechClaim> claim, Doc<TechWorkOrder> order, File photo) => _files.inTurn(() async {
    final small = File('${photo.path}.small');
    try {
      if (!await shrinkImage(photo, small, maxSide: _proofSide)) return false;
      final now = _now();
      // As it is stored and read back: the target says which one it is.
      final at = DateTime.fromMillisecondsSinceEpoch(now.millisecondsSinceEpoch, isUtc: true);
      _repository.setProof(claim.id, TechClaimFile(addedAt: at));
      await _files.send(
        target: _proofTarget(claim.id, at),
        place: ClaimRules.proofPlace(WorkOrderRules.number(order.value), claim.id, at),
        isBlocked: order.value.woNumber == null,
        mimeType: DriveFileRefMimeType.jpeg,
        file: small,
        details: {'woId': order.id, 'addedAt': at.toIso8601String()},
      );
      if (claim.value.proof case final old?) await _forgetProof(claim.id, old);
      return true;
    } on FileSystemException {
      _repository.setProof(claim.id, claim.value.proof);
      return false;
    } finally {
      for (final file in [photo, small]) {
        if (file.existsSync()) await file.delete();
      }
    }
  });

  /// Null when only another phone has it. Throws a [DriveException].
  Future<File?> proof(String partId, TechClaimFile proof) =>
      _files.open(_proofCopy(partId, proof.addedAt), target: _proofTarget(partId, proof.addedAt), sent: proof.file);

  Future<void> removeProof(Doc<TechClaim> claim) async {
    final proof = claim.value.proof;
    if (proof == null) return;
    _repository.setProof(claim.id, null);
    await _forgetProof(claim.id, proof);
  }

  Future<void> _forgetProof(String partId, TechClaimFile proof) async {
    await _files.forget(_proofTarget(partId, proof.addedAt), proof.file);
    await KeptFiles.whilePossible.delete(_proofCopy(partId, proof.addedAt));
  }

  // ------------------------------------------------------------------ all of them

  /// The claim was deleted. The owner does not wait for it.
  void removeAllOf(Doc<TechClaim> claim) => unawaited(
    _files
        .inTurn(() async {
          for (final MapEntry(key: id, value: video) in claim.value.videos.entries) {
            await _files.forget(_videoTarget(claim.id, id), video.file);
          }
          if (claim.value.proof case final proof?) await _forgetProof(claim.id, proof);
        })
        .catchError(_files.onError),
  );

  /// Sends what was waiting for the final number of its work order.
  void release(DocList<TechWorkOrder> orders, List<Upload> uploads) => _files.release(
    orders,
    uploads,
    orderOf: (upload) => isOne(upload) ? _details(upload)['woId'] as String? : null,
    onNumber: (upload) => (order) {
      final (:partId, :isVideo, :id) = _parse(upload);
      final at = DateTime.parse(_details(upload)['addedAt']! as String);
      final (:folder, :name) = isVideo
          ? ClaimRules.videoPlace(order.value.woNumber!, id, at)
          : ClaimRules.proofPlace(order.value.woNumber!, partId, at);
      return _uploads.release(upload, folder: folder, name: name);
    },
    onOrderGone: (_) async {},
  );

  static Map<String, Object?> _details(Upload upload) => jsonDecode(upload.details) as Map<String, Object?>;

  /// "Descartar", of something that could not be sent. [claim] is the one stored now.
  Future<void> discard(Upload upload, Doc<TechClaim>? claim) async {
    await _uploads.discard(upload);
    if (upload.kind == UploadKind.trash || claim == null) return;
    final (:partId, :isVideo, :id) = _parse(upload);
    if (isVideo) return _repository.setVideo(partId, id, null);
    if ('${claim.value.proof?.addedAt.millisecondsSinceEpoch}' == id) _repository.setProof(partId, null);
  }

  static String partOf(Upload upload) => _parse(upload).partId;
}
