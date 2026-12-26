import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/doc.dart';

/// What a quote or a correction teaches the price book. Only [prices] are touched: the ones another
/// device added meanwhile stay. A null price is taken out.
typedef PriceBookWrite = ({
  String id,
  bool isNew,
  Map<String, Object?> fields,
  Map<String, TechShopPrice?> prices,
  String? quotedIn,
  List<({String id, TechPriceObservation value})> observations,
});

abstract interface class PriceBookRepository {
  /// All the entries, by model and description.
  Stream<DocList<TechPriceBookEntry>> watchEntries();
  void write(PriceBookWrite entry);
}
