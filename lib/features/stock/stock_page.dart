import 'dart:async';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/routes.dart';
import '../../app/strings.dart';
import '../../domain/stock/stock_rules.dart';

/// Parts at home that no repair has yet (RF-TECH-22). Only for the owner.
class StockPage extends ConsumerStatefulWidget {
  const StockPage({super.key});

  @override
  ConsumerState<StockPage> createState() => _StockPageState();
}

class _StockPageState extends ConsumerState<StockPage> {
  final _query = TextEditingController();
  bool _isLow = false;
  bool _isArchived = false;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  /// The keyboard of the search does not come back with the list.
  void _open(String route) {
    FocusScope.of(context).unfocus();
    unawaited(context.push(route));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Stock')),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: () => _open(Routes.newLot()),
      icon: const Icon(Icons.add),
      label: const Text('Entrada'),
    ),
    body: AsyncDocs(
      value: ref.watch(stockProvider),
      builder: (context, items) {
        if (items.docs.isEmpty && items.invalid == 0) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.fromLTRB(32, 32, 32, 88),
              child: Text(
                'Ainda não há peças em stock. Registe aqui o que compra para ter em casa. '
                'As peças guardadas de reparações canceladas também aparecem.',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }
        final found = [
          for (final item in items.docs)
            if (StockRules.isArchived(item.value) == _isArchived &&
                (!_isLow || StockRules.isLow(item.value)) &&
                StockRules.matches(item.value, _query.text))
              item,
        ];
        return ListView.builder(
          // The last one stays clear of the button.
          padding: const EdgeInsets.only(bottom: 88),
          itemCount: found.isEmpty ? 2 : found.length + 1,
          itemBuilder: (context, index) => index == 0
              ? _header(items.invalid, Money.sum(found.map((item) => StockRules.value(item.value))))
              : found.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: Text('Nenhuma peça encontrada.')),
                )
              : _ItemTile(found[index - 1], onTap: () => _open(Routes.stockItem(found[index - 1].id))),
        );
      },
    ),
  );

  Widget _header(int invalid, Money value) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Semantics(
          container: true,
          child: TextField(
            controller: _query,
            decoration: const InputDecoration(hintText: 'Peça ou modelo', prefixIcon: Icon(Icons.search)),
            onChanged: (_) => setState(() {}),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Wrap(
          spacing: 8,
          children: [
            FilterChip(
              label: const Text('Stock baixo'),
              selected: _isLow,
              onSelected: (isOn) => setState(() => _isLow = isOn),
            ),
            FilterChip(
              label: const Text('Arquivados'),
              selected: _isArchived,
              onSelected: (isOn) => setState(() => _isArchived = isOn),
            ),
          ],
        ),
      ),
      InvalidNotice(invalid),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: Text('Valor ao custo: ${PtFormat.money(value)}'),
      ),
    ],
  );
}

class _ItemTile extends StatelessWidget {
  const _ItemTile(this.item, {required this.onTap});

  final Doc<TechStockItem> item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final TechStockItem(:quantityOnHand, :avgUnitCostCents) = item.value;
    // Bold, not only coloured.
    final warning = quantityOnHand < 0
        ? 'Saiu mais do que tinha: acerte a quantidade'
        : StockRules.isLow(item.value)
        ? 'Stock baixo'
        : null;
    return ListTile(
      title: Text(TechStrings.stockItem(item.value)),
      subtitle: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text:
                  '${TechStrings.units(quantityOnHand)} · custo médio ${PtFormat.money(avgUnitCostCents)}'
                  '\nValor ${PtFormat.money(StockRules.value(item.value))}',
            ),
            if (warning != null)
              TextSpan(
                text: '\n$warning',
                style: TextStyle(color: Theme.of(context).colorScheme.error, fontWeight: FontWeight.w600),
              ),
          ],
        ),
      ),
      trailing: item.pending ? const PendingIcon() : const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}
