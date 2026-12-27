import 'dart:async';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/routes.dart';
import '../../app/strings.dart';
import '../../domain/price_book/price_book_rules.dart';

/// "Preços de referência": every part already quoted (RF-TECH-68). Only for the owner.
class PriceBookPage extends ConsumerStatefulWidget {
  const PriceBookPage({super.key});

  @override
  ConsumerState<PriceBookPage> createState() => _PriceBookPageState();
}

class _PriceBookPageState extends ConsumerState<PriceBookPage> {
  static const _filters = {
    PriceBookFilter.withoutReference: 'Sem referência',
    PriceBookFilter.stale: 'Desatualizados',
    PriceBookFilter.aboveCompetitor: 'Acima da concorrência',
  };

  final _query = TextEditingController();
  PriceBookFilter? _filter;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pricing = ref.watch(pricingProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Preços de referência')),
      body: AsyncDocs(
        value: ref.watch(priceBookProvider),
        builder: (context, book) {
          if (book.docs.isEmpty && book.invalid == 0) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'Ainda não há preços. Cada orçamento enviado junta aqui as suas peças.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          final filter = _filter;
          final found = [
            for (final entry in book.docs)
              if (PriceBookRules.matches(entry.value, _query.text) &&
                  (filter == null || PriceBookRules.passes(entry.value, filter, today(), pricing)))
                entry,
          ];
          return ListView.builder(
            padding: const EdgeInsets.only(bottom: 24),
            itemCount: found.isEmpty ? 2 : found.length + 1,
            itemBuilder: (context, index) => index == 0
                ? _header(book.invalid)
                : found.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: Text('Nenhuma peça encontrada.')),
                  )
                : _EntryTile(found[index - 1], pricing, onTap: () => _open(found[index - 1].id)),
          );
        },
      ),
    );
  }

  /// The keyboard of the search does not come back with the list.
  void _open(String id) {
    FocusScope.of(context).unfocus();
    unawaited(context.push(Routes.price(id)));
  }

  Widget _header(int invalid) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Semantics(
          container: true,
          child: TextField(
            controller: _query,
            decoration: const InputDecoration(hintText: 'Modelo ou peça', prefixIcon: Icon(Icons.search)),
            onChanged: (_) => setState(() {}),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Wrap(
          spacing: 8,
          children: [
            for (final MapEntry(key: filter, value: label) in _filters.entries)
              FilterChip(
                label: Text(label),
                selected: _filter == filter,
                onSelected: (isOn) => setState(() => _filter = isOn ? filter : null),
              ),
          ],
        ),
      ),
      InvalidNotice(invalid),
    ],
  );
}

class _EntryTile extends StatelessWidget {
  const _EntryTile(this.entry, this.pricing, {required this.onTap});

  final Doc<TechPriceBookEntry> entry;
  final TechPricing pricing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final TechPriceBookEntry(:model, :description, :competitors, :comparable, :lastCostCents, :lastClientUnitCents) =
        entry.value;
    return ListTile(
      title: Text('$description · $model'),
      subtitle: Text(
        [
          [
            'Custo ${PtFormat.money(lastCostCents)}',
            if (lastClientUnitCents != null) 'cliente ${TechStrings.euros(lastClientUnitCents)}',
          ].join(' · '),
          if (!comparable)
            'Não se compara'
          else
            for (final shop in PriceBookRules.activeShops(pricing))
              switch (competitors?[shop.id]) {
                null => '${shop.name}: sem preço',
                final price =>
                  '${shop.name}: ${PtFormat.money(price.priceCents)}'
                      '${PriceBookRules.isStale(price, today(), pricing) ? ' · desatualizado' : ''}',
              },
        ].join('\n'),
      ),
      trailing: entry.pending ? const PendingIcon() : const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}
