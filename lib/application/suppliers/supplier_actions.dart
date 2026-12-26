import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/doc.dart';

import '../../domain/refusal.dart';
import '../../domain/suppliers/supplier_rules.dart';
import 'supplier_repository.dart';

/// Fields of the form. Empty text is "not given".
typedef SupplierDraft = ({
  String name,
  String website,
  String contact,
  TechSupplierWarranty? warranty,
  Money? refundCap,
  String carrier,
  String notes,
});

/// Use cases of the suppliers (RF-TECH-81). A refused change throws [RefusedException].
final class SupplierActions {
  const SupplierActions(this._repository);

  final SupplierRepository _repository;

  ({String id, TechSupplier supplier}) create(SupplierDraft draft, Iterable<Doc<TechSupplier>> known) {
    _checkName(known, draft.name);
    final id = _repository.newId();
    final supplier = _filled(const TechSupplier(name: '', active: true, schemaVersion: 1), draft);
    _repository.create(id, supplier);
    return (id: id, supplier: supplier);
  }

  void update(Doc<TechSupplier> before, SupplierDraft draft, Iterable<Doc<TechSupplier>> known) {
    _checkName(known, draft.name, except: before.id);
    _repository.update(before, _filled(before.value, draft));
  }

  /// Parts keep the name and the warranty they were bought with.
  void setActive(Doc<TechSupplier> supplier, {required bool isActive}) =>
      _repository.update(supplier, supplier.value.copyWith(active: isActive));

  static void _checkName(Iterable<Doc<TechSupplier>> known, String name, {String? except}) {
    if (SupplierRules.isTaken(known, name, except: except)) throw const RefusedException(Refusal.supplierExists);
  }

  static TechSupplier _filled(TechSupplier supplier, SupplierDraft draft) => supplier.copyWith(
    name: SupplierRules.cleanName(draft.name),
    website: _text(draft.website),
    contact: _text(draft.contact),
    warranty: draft.warranty,
    returnShippingRefundCapCents: draft.refundCap,
    defaultCarrier: _text(draft.carrier),
    notes: _text(draft.notes),
  );

  static String? _text(String text) => text.trim().isEmpty ? null : text.trim();
}
