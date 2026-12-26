import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/doc.dart';

abstract interface class SupplierRepository {
  /// All of them, archived ones too, by name.
  Stream<DocList<TechSupplier>> watchSuppliers();

  String newId();
  void create(String id, TechSupplier supplier);

  /// Writes only what changed.
  void update(Doc<TechSupplier> before, TechSupplier after);
}
