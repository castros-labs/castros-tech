import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/strings.dart';
import '../../app/widgets/missing_page.dart';
import '../../app/widgets/quote_views.dart';
import '../../app/widgets/section_title.dart';
import '../../app/widgets/shop_price_field.dart';
import '../../domain/price_book/price_book_rules.dart';

/// A part of the price book: the prices of the shops can be corrected here.
class PricePage extends ConsumerWidget {
  const PricePage(this.id, {super.key});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) => AsyncDocs(
    value: ref.watch(priceBookProvider),
    builder: (context, book) {
      final entry = book.find(id);
      return entry == null ? const MissingPage('Esta peça já não existe.') : _PriceForm(entry);
    },
  );
}

class _PriceForm extends ConsumerStatefulWidget {
  const _PriceForm(this.entry);

  final Doc<TechPriceBookEntry> entry;

  @override
  ConsumerState<_PriceForm> createState() => _PriceFormState();
}

class _PriceFormState extends ConsumerState<_PriceForm> {
  final _form = GlobalKey<FormState>();

  /// What the form started from: only what changed here is written.
  late final TechPriceBookEntry _before = widget.entry.value;
  late final Map<String, TechShopPrice?> _prices = {...?_before.competitors};
  late bool _isComparable = _before.comparable;

  void _save() {
    if (!_form.currentState!.validate()) return;
    final actions = ref.read(priceBookActionsProvider);
    for (final MapEntry(key: shop, value: price) in _prices.entries) {
      if (price != _before.competitors?[shop]) actions.setPrice(widget.entry, shop, price?.priceCents);
    }
    if (_isComparable != _before.comparable) actions.setComparable(widget.entry, isComparable: _isComparable);
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final pricing = ref.watch(pricingProvider);
    final TechPriceBookEntry(:description, :model, :lastCostCents, :lastClientUnitCents, :lastQuotedOn, :quotedIn) =
        widget.entry.value;
    return FormScaffold(
      title: description,
      action: TechStrings.save,
      onAction: _save,
      child: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.only(top: 8, bottom: 24),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(model, style: Theme.of(context).textTheme.titleMedium),
            ),
            AmountRow('Último custo', PtFormat.money(lastCostCents)),
            if (lastClientUnitCents != null)
              AmountRow('Último preço ao cliente', TechStrings.euros(lastClientUnitCents)),
            AmountRow('Último orçamento', PtFormat.date(lastQuotedOn)),
            AmountRow('Reparações orçamentadas', '${quotedIn.length}'),
            const SectionTitle('Lojas de referência'),
            SwitchListTile(
              title: const Text('Comparar com as lojas'),
              value: _isComparable,
              onChanged: (isComparable) => setState(() => _isComparable = isComparable),
            ),
            for (final shop in PriceBookRules.activeShops(pricing))
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: ShopPriceField(
                  shop: shop,
                  price: _before.competitors?[shop.id],
                  pricing: pricing,
                  onChanged: (price) => _prices[shop.id] = price,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
