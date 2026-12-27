import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/store.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../../application/files/invoice_repository.dart';
import '../../domain/files/invoice_rules.dart';
import 'tech_store.dart';

/// `tech/main/invoices`.
class FirestoreInvoiceRepository implements InvoiceRepository {
  const FirestoreInvoiceRepository(this._store);

  final TechStore _store;

  CollectionReference<Map<String, dynamic>> get _invoices => _store.collection('invoices');

  @override
  Stream<DocList<TechInvoice>> watch(InvoiceOwner owner) => _store.watch(
    _invoices.where(switch (owner.of) {
      InvoiceOf.order => 'woId',
      InvoiceOf.stockItem => 'stockItemId',
      InvoiceOf.expense => 'expenseId',
    }, isEqualTo: owner.id),
    TechInvoice.fromJson,
    (a, b) => a.value.addedAt.compareTo(b.value.addedAt),
  );

  @override
  String newId() => _invoices.doc().id;

  @override
  void add(String id, TechInvoice invoice) {
    final json = TechInvoice.fromJson(invoice.toJson()).toJson();
    _store.commit((batch) => batch.set(_invoices.doc(id), forCreate(TechStore.withTimestamps(json))));
  }

  @override
  void removePart(String id, String partId) => _store.commit(
    (batch) => batch.update(_invoices.doc(id), {
      'partIds': FieldValue.arrayRemove([partId]),
      'updatedAt': FieldValue.serverTimestamp(),
    }),
  );

  @override
  void delete(String id) => _store.commit((batch) => batch.delete(_invoices.doc(id)));
}
