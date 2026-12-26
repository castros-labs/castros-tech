import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:material_ui/material_ui.dart';

import '../strings.dart';

/// A label and its amount, on the same line while they fit.
class AmountRow extends StatelessWidget {
  const AmountRow(this.label, this.amount, {super.key, this.isStrong = false});

  final String label;
  final String amount;
  final bool isStrong;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final style = isStrong ? theme.titleLarge : theme.bodyLarge;
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 16,
          children: [
            Text(label, style: style),
            Text(amount, style: style),
          ],
        ),
      ),
    );
  }
}

/// The quote as the client sees it (RF-TECH-66). [TechQuote] has no cost, margin or shop to show.
class ClientQuoteView extends StatelessWidget {
  const ClientQuoteView(this.quote, {super.key});

  final TechQuote quote;

  @override
  Widget build(BuildContext context) {
    final TechQuote(:lines, :shippingCents, :laborCents, :totalCents) = quote;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final line in lines)
          AmountRow(
            line.quantity == 1 ? line.description : '${line.quantity} × ${line.description}',
            line.isGift
                ? 'Oferta · ${TechStrings.euros(Money.zero)}'
                : TechStrings.euros(line.clientUnitCents * line.quantity),
          ),
        if (shippingCents.isPositive) AmountRow('Portes', TechStrings.euros(shippingCents)),
        if (laborCents.isNegative)
          AmountRow('Desconto', TechStrings.euros(laborCents))
        else
          AmountRow('Mão de obra', TechStrings.euros(laborCents)),
        AmountRow('Total', TechStrings.euros(totalCents), isStrong: true),
      ],
    );
  }
}

String _shopName(TechPricing pricing, String? id) =>
    pricing.referenceShops.where((shop) => shop.id == id).firstOrNull?.name ?? 'outra loja';

/// "87,6% da Loja B". The colour is never the only sign.
class ComparisonStatus extends StatelessWidget {
  const ComparisonStatus(this.comparison, this.pricing, {super.key});

  final TechQuoteComparison comparison;
  final TechPricing pricing;

  @override
  Widget build(BuildContext context) {
    final TechQuoteComparison(:status, :cheapestShopId, :competitorTotalCents, :ratioBp) = comparison;
    final shop = _shopName(pricing, cheapestShopId);
    final ratio = ratioBp == null ? '' : '${TechStrings.percent(ratioBp)} da $shop';
    final (sign, text) = switch (status) {
      TechComparisonStatus.competitive => ('🟢', ratio),
      TechComparisonStatus.close => ('🟡', '$ratio, perto do preço dela'),
      TechComparisonStatus.aboveCompetitor => (
        '🔴',
        'Preço acima da concorrência: $shop, ${PtFormat.money(competitorTotalCents!)}',
      ),
      TechComparisonStatus.incomplete => ('⚪', 'Sem referência completa'),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(child: Text(sign)),
          const SizedBox(width: 8),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}

/// Costs, profit and shops. Closed until the owner opens it: the client may be looking.
class InternalQuoteView extends StatelessWidget {
  const InternalQuoteView({
    super.key,
    required this.internal,
    required this.clientParts,
    required this.pricing,
    this.perShop = const {},
    this.explanation,
  });

  final TechQuoteInternal internal;
  final Money clientParts;
  final TechPricing pricing;
  final Map<String, Money?> perShop;

  /// Why the total was moved, or was not. It can speak of the profit.
  final String? explanation;

  @override
  Widget build(BuildContext context) {
    final TechQuoteInternal(:partsCostCents, :profitCents, :comparison, :input) = internal;
    final margin = clientParts - partsCostCents;
    return ExpansionTile(
      leading: const Icon(Icons.visibility_off_outlined),
      title: const Text('Só para si'),
      subtitle: const Text('Custos, margem, lucro e lojas'),
      shape: const Border(),
      childrenPadding: const EdgeInsets.only(bottom: 8),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AmountRow('Custo das peças', PtFormat.money(partsCostCents)),
        if (input.shippingCostCents.isPositive) AmountRow('Custo dos portes', PtFormat.money(input.shippingCostCents)),
        AmountRow(
          'Margem nas peças',
          [
            PtFormat.money(margin),
            if (partsCostCents.isPositive)
              TechStrings.percent(Money(margin.cents * 10000).ratio(1, partsCostCents.cents).cents),
          ].join(' · '),
        ),
        AmountRow('Lucro previsto', PtFormat.money(profitCents)),
        for (final MapEntry(key: shop, value: total) in perShop.entries)
          AmountRow(_shopName(pricing, shop), total == null ? 'Sem preço' : PtFormat.money(total)),
        if (comparison case TechQuoteComparison(:final targetCents?, :final ceilingCents?)) ...[
          AmountRow('Alvo', PtFormat.money(targetCents)),
          AmountRow('Teto', PtFormat.money(ceilingCents)),
        ],
        if (comparison != null) ComparisonStatus(comparison, pricing),
        if (explanation case final text?) Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 4), child: Text(text)),
      ],
    );
  }
}
