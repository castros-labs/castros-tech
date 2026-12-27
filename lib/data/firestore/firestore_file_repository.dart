import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/store.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../../application/files/file_repository.dart';
import 'tech_store.dart';

/// `tech/main/workOrders/{id}/photos` and `documents`.
class FirestoreFileRepository implements FileRepository {
  const FirestoreFileRepository(this._store);

  final TechStore _store;

  DocumentReference<Map<String, dynamic>> _order(String id) => _store.collection('workOrders').doc(id);
  CollectionReference<Map<String, dynamic>> _photos(String orderId) => _order(orderId).collection('photos');
  CollectionReference<Map<String, dynamic>> _documents(String orderId) => _order(orderId).collection('documents');

  @override
  Stream<DocList<TechPhoto>> watchPhotos(String orderId) =>
      _store.watch(_photos(orderId), TechPhoto.fromJson, (a, b) => a.value.takenAt.compareTo(b.value.takenAt));

  @override
  Stream<DocList<TechDocument>> watchDocuments(String orderId) => _store.watch(
    _documents(orderId),
    TechDocument.fromJson,
    (a, b) => a.value.generatedAt.compareTo(b.value.generatedAt),
  );

  @override
  String newId() => _store.collection('workOrders').doc().id;

  @override
  void addPhoto(String orderId, String id, TechPhoto photo, {required int count}) {
    final json = TechPhoto.fromJson(photo.toJson()).toJson();
    _store.commit((batch) {
      batch.set(_photos(orderId).doc(id), forCreate(TechStore.withTimestamps(json)));
      _setCount(batch, orderId, count);
    });
  }

  @override
  void setPhotoKind(String orderId, String id, TechPhotoKind kind) => _store.commit(
    (batch) => batch.update(_photos(orderId).doc(id), {'kind': kind.wire, 'updatedAt': FieldValue.serverTimestamp()}),
  );

  @override
  void deletePhoto(String orderId, String id, {required int count}) => _store.commit((batch) {
    batch.delete(_photos(orderId).doc(id));
    _setCount(batch, orderId, count);
  });

  /// As counted on this phone: the next change on any of them puts it right.
  void _setCount(WriteBatch batch, String orderId, int count) =>
      batch.update(_order(orderId), {'photoCount': count, 'updatedAt': FieldValue.serverTimestamp()});

  @override
  void addDocument(String orderId, String id, TechDocument document) {
    final json = TechDocument.fromJson(document.toJson()).toJson();
    _store.commit((batch) => batch.set(_documents(orderId).doc(id), forCreate(TechStore.withTimestamps(json))));
  }

  @override
  void deleteDocument(String orderId, String id) => _store.commit((batch) => batch.delete(_documents(orderId).doc(id)));

  @override
  Future<bool> orderExists(String orderId) =>
      _store.anyOnServer([_store.collection('workOrders').where(FieldPath.documentId, isEqualTo: orderId)]);
}
