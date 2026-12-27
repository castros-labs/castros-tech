import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/doc.dart';

import '../workorders/work_order_rules.dart';
import 'photo_rules.dart';

/// What the invoices are read by: a page only asks for its own.
enum InvoiceOf { order, stockItem, expense }

typedef InvoiceOwner = ({InvoiceOf of, String id});

/// Something bought, that can have invoices.
final class Purchase {
  const Purchase._(this.owner, this.boughtOn, {this.partIds, this.movementId, this.number, this.isNumbered = true});

  /// Parts of [order] bought together.
  Purchase.parts(Doc<TechWorkOrder> order, List<String> partIds, LisbonDate boughtOn)
    : this._(
        (of: InvoiceOf.order, id: order.id),
        boughtOn,
        partIds: partIds,
        number: WorkOrderRules.number(order.value),
        isNumbered: order.value.woNumber != null,
      );

  /// The lot that the movement [movementId] brought in.
  const Purchase.lot(String itemId, String movementId, LisbonDate boughtOn)
    : this._((of: InvoiceOf.stockItem, id: itemId), boughtOn, movementId: movementId);

  const Purchase.expense(String id, LisbonDate boughtOn) : this._((of: InvoiceOf.expense, id: id), boughtOn);

  final InvoiceOwner owner;
  final LisbonDate boughtOn;
  final List<String>? partIds;
  final String? movementId;

  /// Of the work order, final or provisional.
  final String? number;

  /// A provisional number has no folder yet.
  final bool isNumbered;

  bool has(TechInvoice invoice) => switch (owner.of) {
    InvoiceOf.order => partIds!.any((id) => invoice.partIds?.contains(id) ?? false),
    InvoiceOf.stockItem => invoice.movementId == movementId,
    InvoiceOf.expense => invoice.expenseId == owner.id,
  };

  TechInvoice invoice(DateTime at) => TechInvoice(
    woId: owner.of == InvoiceOf.order ? owner.id : null,
    partIds: partIds,
    stockItemId: owner.of == InvoiceOf.stockItem ? owner.id : null,
    movementId: movementId,
    expenseId: owner.of == InvoiceOf.expense ? owner.id : null,
    addedAt: at,
    schemaVersion: 1,
  );

  FilePlace place(String invoiceId) => InvoiceRules.place(owner.of, invoiceId, boughtOn, number: number);
}

/// Invoices of the suppliers (RF-TECH-19; `invoice…` and `samePurchase` of `tech-documents.json`).
abstract final class InvoiceRules {
  /// Of each purchase.
  static const max = 5;

  /// Of paper, in one invoice.
  static const maxPages = 10;

  static int room(int count, {int adding = 1}) => adding.clamp(0, (max - count).clamp(0, max));

  static FilePlace place(InvoiceOf of, String invoiceId, LisbonDate boughtOn, {String? number}) {
    // Two of the same day still have different names.
    final name = 'fatura_${boughtOn}_${invoiceId.substring(invoiceId.length - 4)}.pdf';
    return switch (of) {
      InvoiceOf.order => (folder: PhotoRules.folder(number!), name: '${number}_$name'),
      InvoiceOf.stockItem => (folder: 'Tech/Stock/${boughtOn.year}', name: name),
      InvoiceOf.expense => (folder: 'Tech/Consumiveis/${boughtOn.year}', name: name),
    };
  }

  /// How many [partId] has.
  static int of(DocList<TechInvoice>? invoices, String partId) =>
      invoices?.docs.where((invoice) => invoice.value.partIds?.contains(partId) ?? false).length ?? 0;

  /// The parts that most likely came with [partId], itself included.
  static List<String> samePurchase(Iterable<Doc<TechPart>> parts, String partId) {
    (String?, LisbonDate?, String?) purchase(TechPart part) => (part.supplierId, part.orderedOn, part.orderRef);
    final bought = parts.firstWhere((part) => part.id == partId).value;
    return [
      for (final Doc(:id, :value) in parts)
        if (id == partId ||
            (bought.supplierId != null && value.deletedAt == null && purchase(value) == purchase(bought)))
          id,
    ];
  }

  /// The purchase of [partId] was annulled: an invoice of nothing else goes to the trash, one that is
  /// also of other parts stays with them.
  static ({List<String> trash, Map<String, List<String>> keep}) afterAnnul(
    Iterable<({String id, List<String> partIds})> invoices,
    String partId,
  ) {
    final trash = <String>[];
    final keep = <String, List<String>>{};
    for (final (:id, :partIds) in invoices) {
      if (!partIds.contains(partId)) continue;
      final left = [...partIds.where((other) => other != partId)];
      left.isEmpty ? trash.add(id) : keep[id] = left;
    }
    return (trash: trash, keep: keep);
  }
}
