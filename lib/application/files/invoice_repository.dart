import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/doc.dart';

import '../../domain/files/invoice_rules.dart';

/// Invoices of what was bought. They are only read while a page shows their purchase.
abstract interface class InvoiceRepository {
  /// The oldest first.
  Stream<DocList<TechInvoice>> watch(InvoiceOwner owner);

  String newId();
  void add(String id, TechInvoice invoice);

  /// It stays the invoice of its other parts.
  void removePart(String id, String partId);
  void delete(String id);
}
