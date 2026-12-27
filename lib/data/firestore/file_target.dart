import 'dart:async';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

/// Writes in the photo or in the PDF where its file is. It runs in the background worker, so it waits
/// for the server. Repeating it changes nothing.
class FileTarget implements UploadTarget {
  const FileTarget();

  static const _timeout = Duration(seconds: 20);
  static const _fromServer = GetOptions(source: Source.server);

  /// Such as `workOrders/{id}/photos/{photoId}`.
  static DocumentReference<Map<String, dynamic>> _document(Upload upload) =>
      FirebaseFirestore.instance.doc('tech/main/${upload.target}');

  /// Recorded or deleted without a connection, it may still be on its way.
  static Future<void> _afterOwnWrites() => FirebaseFirestore.instance.waitForPendingWrites().timeout(_timeout);

  @override
  Future<bool> attach(Upload upload, DriveFileRef file) async {
    await _afterOwnWrites();
    final document = _document(upload);
    final stored = (await document.get(_fromServer).timeout(_timeout)).data();
    // Deleted meanwhile, on any device.
    if (stored == null) return false;
    if (stored['file'] case {'fileId': final String id}) return id == file.fileId;
    await document
        .update({
          'file': {...file.toJson(), 'uploadedAt': Timestamp.fromDate(file.uploadedAt)},
          'updatedAt': FieldValue.serverTimestamp(),
        })
        .timeout(_timeout);
    return true;
  }

  /// The same photo twice in a work order is one file in its folder.
  @override
  Future<bool> isUsed(Upload upload, String driveId) async {
    await _afterOwnWrites();
    final found = await _document(upload).parent
        .where('file.fileId', isEqualTo: driveId)
        .limit(1)
        .get(_fromServer)
        .timeout(_timeout);
    return found.docs.isNotEmpty;
  }
}
