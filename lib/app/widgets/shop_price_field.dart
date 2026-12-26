import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/price_book/price_book_rules.dart';
import '../providers.dart';

/// Price of the service in a shop. Always optional. A new price, or an old one confirmed, is of today.
class ShopPriceField extends StatefulWidget {
  const ShopPriceField({
    super.key,
    required this.shop,
    required this.price,
    required this.pricing,
    required this.onChanged,
  });

  final TechReferenceShop shop;
  final TechShopPrice? price;
  final TechPricing pricing;
  final ValueChanged<TechShopPrice?> onChanged;

  @override
  State<ShopPriceField> createState() => _ShopPriceFieldState();
}

class _ShopPriceFieldState extends State<ShopPriceField> {
  late TechShopPrice? _price = widget.price;

  void _set(TechShopPrice? price) {
    setState(() => _price = price);
    widget.onChanged(price);
  }

  void _type(Money? amount) => _set(
    amount == null || !amount.isPositive
        ? null
        : amount == widget.price?.priceCents
        ? widget.price
        : TechShopPrice(priceCents: amount, observedOn: today()),
  );

  @override
  Widget build(BuildContext context) {
    final price = _price;
    final isStale = price != null && PriceBookRules.isStale(price, today(), widget.pricing);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        EuroField(
          label: 'Preço na ${widget.shop.name} (opcional)',
          helperText: price == null
              ? 'Serviço completo, com mão de obra'
              : '${isStale ? 'Desatualizado: visto' : 'Visto'} a ${PtFormat.date(price.observedOn)}',
          initialValue: widget.price?.priceCents,
          isRequired: false,
          onChanged: _type,
        ),
        if (isStale)
          TextButton(
            onPressed: () => _set(TechShopPrice(priceCents: price.priceCents, observedOn: today())),
            child: const Text('Continua a ser este'),
          ),
      ],
    );
  }
}

/// "150" → 15000 basis points.
class PercentField extends StatelessWidget {
  const PercentField({super.key, required this.label, required this.initialValue, required this.onChanged});

  final String label;
  final int? initialValue;
  final ValueChanged<int?> onChanged;

  // Two decimals, like an amount: hundredths of a percent are basis points.
  static int? _parse(String? text) => switch (EuroField.parse(text ?? '')) {
    final value? when !value.isNegative && value.cents <= 1000000 => value.cents,
    _ => null,
  };

  @override
  Widget build(BuildContext context) => TextFormField(
    initialValue: switch (initialValue) {
      null => '',
      final value when value % 100 == 0 => '${value ~/ 100}',
      final value => PtFormat.euroInput(Money(value)),
    },
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[0-9.,]')), LengthLimitingTextInputFormatter(8)],
    decoration: InputDecoration(labelText: label, suffixText: '%'),
    onChanged: (text) => onChanged(_parse(text)),
    validator: (text) => _parse(text) == null ? 'Percentagem inválida. Exemplo: 150' : null,
  );
}
