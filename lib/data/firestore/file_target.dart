import 'dart:async';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

/// Writes in the photo, in the PDF or in the claim where its file is. It runs in the background worker, so
/// it waits for the server. Repeating it changes nothing.
class FileTarget implements UploadTarget {
  const FileTarget();

  static const _timeout = Duration(seconds: 20);
  static const _fromServer = GetOptions(source: Source.server);

  static CollectionReference<Map<String, dynamic>> _collection(String path) =>
      FirebaseFirestore.instance.collection('tech/main/$path');

  /// The document of [upload], and the field that has its file: `workOrders/{id}/photos/{photoId}` is a
  /// document of its own, `claims/{partId}/videos/{videoId}` and `claims/{partId}/proof/{addedAt}` are not.
  static ({DocumentReference<Map<String, dynamic>> document, String? videoId, String? proofAt}) _place(Upload upload) {
    if (upload.target.split('/') case ['claims', final partId, final field, final id]) {
      final isVideo = field == 'videos';
      return (document: _collection('claims').doc(partId), videoId: isVideo ? id : null, proofAt: isVideo ? null : id);
    }
    return (document: FirebaseFirestore.instance.doc('tech/main/${upload.target}'), videoId: null, proofAt: null);
  }

  /// Recorded or deleted without a connection, it may still be on its way.
  static Future<void> _afterOwnWrites() => FirebaseFirestore.instance.waitForPendingWrites().timeout(_timeout);

  @override
  Future<bool> attach(Upload upload, DriveFileRef file) async {
    await _afterOwnWrites();
    final (:document, :videoId, :proofAt) = _place(upload);
    final data = (await document.get(_fromServer).timeout(_timeout)).data();
    if (data == null) return false;
    final (stored, field) = videoId != null
        ? (_in(_map(data['videos']), videoId), 'videos.$videoId.file')
        : proofAt != null
        ? (_proofOf(data, proofAt), 'proof.file')
        : (data, 'file');
    // Deleted meanwhile, on any device.
    if (stored == null || document.parent.id == 'claims' && data['deletedAt'] != null) return false;
    if (stored['file'] case {'fileId': final String id}) return id == file.fileId;
    await document
        .update({
          field: {...file.toJson(), 'uploadedAt': Timestamp.fromDate(file.uploadedAt)},
          'updatedAt': FieldValue.serverTimestamp(),
        })
        .timeout(_timeout);
    return true;
  }

  static Map<String, dynamic>? _map(Object? value) => value is Map<String, dynamic> ? value : null;
  static Map<String, dynamic>? _in(Map<String, dynamic>? map, String key) => _map(map?[key]);

  /// Null when another one took its place.
  static Map<String, dynamic>? _proofOf(Map<String, dynamic> claim, String at) {
    final proof = _map(claim['proof']);
    return switch (proof) {
      {'addedAt': final Timestamp addedAt} when '${addedAt.millisecondsSinceEpoch}' == at => proof,
      _ => null,
    };
  }

  /// The same content twice is one file in its folder, and the photos, the PDFs and the claims of a work
  /// order share theirs.
  @override
  Future<bool> isUsed(Upload upload, String driveId) async {
    await _afterOwnWrites();
    final (:document, videoId: _, proofAt: _) = _place(upload);
    if (document.parent.id == 'invoices') return _has(document.parent, driveId);
    final String woId;
    if (document.parent.id == 'claims') {
      final claim = (await document.get(_fromServer).timeout(_timeout)).data();
      if (claim == null) return false;
      woId = claim['woId'] as String;
    } else {
      woId = document.parent.parent!.id;
    }
    final order = _collection('workOrders').doc(woId);
    if (await _has(order.collection('photos'), driveId) || await _has(order.collection('documents'), driveId)) {
      return true;
    }
    final claims = await _collection('claims').where('woId', isEqualTo: woId).get(_fromServer).timeout(_timeout);
    return claims.docs
        .map((claim) => claim.data())
        .where((claim) => claim['deletedAt'] == null)
        .expand((claim) => [...?_map(claim['videos'])?.values, claim['proof']])
        .any((stored) => _in(_map(stored), 'file')?['fileId'] == driveId);
  }

  static Future<bool> _has(CollectionReference<Map<String, dynamic>> files, String driveId) async {
    final found = await files.where('file.fileId', isEqualTo: driveId).limit(1).get(_fromServer).timeout(_timeout);
    return found.docs.isNotEmpty;
  }
}
