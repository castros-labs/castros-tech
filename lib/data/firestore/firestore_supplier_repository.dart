import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/store.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../../application/suppliers/supplier_repository.dart';
import 'tech_store.dart';

/// `tech/main/suppliers`.
class FirestoreSupplierRepository implements SupplierRepository {
  const FirestoreSupplierRepository(this._store);

  final TechStore _store;

  CollectionReference<Map<String, dynamic>> get _suppliers => _store.collection('suppliers');

  @override
  Stream<DocList<TechSupplier>> watchSuppliers() => _store.watchCached(
    _suppliers,
    TechSupplier.fromJson,
    (a, b) => normalizeText(a.value.name).compareTo(normalizeText(b.value.name)),
  );

  @override
  String newId() => _suppliers.doc().id;

  @override
  void create(String id, TechSupplier supplier) =>
      _store.commit((batch) => batch.set(_suppliers.doc(id), forCreate(_checked(supplier))));

  @override
  void update(Doc<TechSupplier> before, TechSupplier after) =>
      _store.commitChanges(_suppliers.doc(before.id), before.value.toJson(), _checked(after));

  static Map<String, Object?> _checked(TechSupplier supplier) => TechSupplier.fromJson(supplier.toJson()).toJson();
}
