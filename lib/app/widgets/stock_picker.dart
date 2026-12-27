import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/stock/stock_rules.dart';
import '../providers.dart';
import '../strings.dart';

/// Asks which part of the stock is used. The ones of [model] come first (RF-TECH-21).
Future<Doc<TechStockItem>?> pickFromStock(BuildContext context, {required String model}) {
  FocusScope.of(context).unfocus();
  return Navigator.of(context)
      .push(MaterialPageRoute<Doc<TechStockItem>>(fullscreenDialog: true, builder: (context) => _StockPicker(model)));
}

/// "Tem 3 em stock", or that they will not be enough. [taken] are already out for this same part.
String stockNote(TechStockItem? item, int quantity, {int taken = 0}) {
  final available = (item?.quantityOnHand ?? 0) + taken;
  return available >= quantity
      ? 'Tem ${TechStrings.units(available)} em stock.'
      : 'Só tem ${TechStrings.units(available)} em stock. Pode continuar, mas acerte depois a quantidade.';
}

class _StockPicker extends ConsumerStatefulWidget {
  const _StockPicker(this.model);

  final String model;

  @override
  ConsumerState<_StockPicker> createState() => _StockPickerState();
}

class _StockPickerState extends ConsumerState<_StockPicker> {
  String _query = '';

  bool _isOfModel(TechStockItem item) =>
      item.model != null && normalizeText(item.model!) == normalizeText(widget.model);

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Escolher do stock')),
    body: AsyncDocs(
      value: ref.watch(stockProvider),
      builder: (context, items) {
        final found = [
          ...items.docs.where((item) => !StockRules.isArchived(item.value) && StockRules.matches(item.value, _query)),
        ];
        final sorted = [
          ...found.where((item) => _isOfModel(item.value)),
          ...found.where((item) => !_isOfModel(item.value)),
        ];
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: TextField(
                decoration: const InputDecoration(hintText: 'Peça ou modelo', prefixIcon: Icon(Icons.search)),
                onChanged: (query) => setState(() => _query = query),
              ),
            ),
            Expanded(
              child: sorted.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Text(
                          items.docs.isEmpty
                              ? 'Ainda não há peças em stock. Registe uma entrada no separador Stock.'
                              : 'Nenhuma peça encontrada.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.only(bottom: 24),
                      itemCount: sorted.length,
                      itemBuilder: (context, index) {
                        final item = sorted[index];
                        return ListTile(
                          title: Text(TechStrings.stockItem(item.value)),
                          subtitle: Text(
                            '${TechStrings.units(item.value.quantityOnHand)} · '
                            'custo médio ${PtFormat.money(item.value.avgUnitCostCents)}',
                          ),
                          onTap: () => Navigator.pop(context, item),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    ),
  );
}
