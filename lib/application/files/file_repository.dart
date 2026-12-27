import 'dart:typed_data';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/doc.dart';

/// `photos` and `documents` of a work order.
abstract interface class FileRepository {
  /// The oldest first.
  Stream<DocList<TechPhoto>> watchPhotos(String orderId);
  Stream<DocList<TechDocument>> watchDocuments(String orderId);

  String newId();

  /// [count] is how many the work order has from now on.
  void addPhoto(String orderId, String id, TechPhoto photo, {required int count});
  void setPhotoKind(String orderId, String id, TechPhotoKind kind);
  void deletePhoto(String orderId, String id, {required int count});

  void addDocument(String orderId, String id, TechDocument document);
  void deleteDocument(String orderId, String id);

  /// Asked to the server. Offline it throws `RefusedException(needsConnection)`.
  Future<bool> orderExists(String orderId);
}

/// Draws a PDF, also without a connection.
abstract interface class DocumentRenderer {
  Future<Uint8List> render(WoDocument document);
}
