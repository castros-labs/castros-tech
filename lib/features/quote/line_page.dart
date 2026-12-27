import 'dart:async';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/strings.dart';
import '../../app/widgets/form_fields_view.dart';
import '../../app/widgets/section_title.dart';
import '../../app/widgets/shop_price_field.dart';
import '../../app/widgets/stock_picker.dart';
import '../../domain/price_book/price_book_rules.dart';
import '../../domain/pricing/pricing.dart';

sealed class LineResult {
  const LineResult();
}

final class LineSaved extends LineResult {
  const LineSaved(this.line);

  final TechQuoteLineInput line;
}

final class LineRemoved extends LineResult {
  const LineRemoved();
}

enum _Origin { toBuy, stock, inHand }

/// One part of the quote: what it is, what it costs, its margin and what the shops charge.
class LinePage extends ConsumerStatefulWidget {
  const LinePage({
    super.key,
    this.line,
    required this.newId,
    required this.others,
    required this.device,
    this.purchased,
    this.taken,
  });

  final TechQuoteLineInput? line;
  final String newId;

  /// The other lines: a gift can choose which one carries its cost.
  final List<TechQuoteLineInput> others;
  final TechDeviceSnapshot device;

  /// Bought for an earlier quote: its cost and its quantity are the ones of the purchase.
  final TechPart? purchased;

  /// Already taken from the stock for an earlier quote.
  final TechPart? taken;

  @override
  ConsumerState<LinePage> createState() => _LinePageState();
}

class _LinePageState extends ConsumerState<LinePage> {
  static const _auto = TechMargin(mode: TechMarginMode.auto);
  static const _free = TechMargin(mode: TechMarginMode.price, value: 0);

  final _form = GlobalKey<FormState>();
  late TechPartType? _type = widget.line?.partType;
  late final _description = TextEditingController(text: widget.line?.description);
  late final _model = TextEditingController(text: widget.line?.model ?? TechStrings.snapshotName(widget.device));
  late final _quantity = TextEditingController(text: '${widget.line?.quantity ?? 1}');
  late Money? _cost = widget.line?.unitCostCents;
  late TechMargin _margin = widget.line?.margin ?? _auto;
  late bool _isGift = widget.line?.isGift ?? false;
  late String? _host = widget.line?.giftHostId;
  late String? _stockItemId = widget.line?.stockItemId;
  late _Origin _origin = _stockItemId != null
      ? _Origin.stock
      : widget.line?.isInHand ?? false
      ? _Origin.inHand
      : _Origin.toBuy;
  late bool _isComparable = widget.line?.comparable ?? true;
  late Map<String, TechShopPrice> _prices = widget.line?.competitors ?? const {};

  /// Fields that the price book filled in are built again.
  int _version = 0;
  int _marginVersion = 0;

  /// Part whose shop prices are in the form.
  late String? _pricedKey = widget.line == null ? null : _key(widget.line!.partType);

  @override
  void dispose() {
    _description.dispose();
    _model.dispose();
    _quantity.dispose();
    super.dispose();
  }

  Iterable<TechPriceBookEntry> get _book =>
      (ref.read(priceBookProvider).value?.docs ?? const <Doc<TechPriceBookEntry>>[]).map((entry) => entry.value);

  String _key(TechPartType type) =>
      PriceBookRules.partKey(widget.device.category, _model.text, type, _description.text);

  TechPriceBookEntry? _known(TechPartType type) {
    final key = _key(type);
    return _book.where((entry) => entry.partKey == key).firstOrNull;
  }

  void _choose(TechPriceBookEntry entry) => setState(() {
    _type = entry.partType;
    _description.text = entry.description;
    _cost = entry.lastCostCents;
    _margin = entry.lastMargin ?? _auto;
    _isComparable = entry.comparable;
    _prices = entry.competitors ?? const {};
    _pricedKey = entry.partKey;
    _version++;
  });

  Future<void> _changeOrigin(_Origin origin) async {
    if (origin != _Origin.stock) {
      setState(() {
        _origin = origin;
        _stockItemId = null;
        _version++;
      });
      return;
    }
    final item = await pickFromStock(context, model: _model.text);
    if (item == null || !mounted) return;
    setState(() {
      _origin = _Origin.stock;
      _stockItemId = item.id;
      // What the client reads can already be written.
      if (_type != item.value.partType || _description.text.trim().isEmpty) _description.text = item.value.description;
      _type = item.value.partType;
      _learn();
    });
    _changeCost(item.value.avgUnitCostCents);
  }

  void _changeType(TechPartType? type) {
    if (type == null) return;
    // A description still as proposed follows the type.
    final proposed = _type == null ? '' : TechStrings.partTypes[_type]!;
    setState(() {
      if (_description.text.trim().isEmpty || _description.text == proposed) {
        _description.text = type == TechPartType.other ? '' : TechStrings.partTypes[type]!;
      }
      _type = type;
      _learn();
    });
  }

  /// Shop prices of the part as it is now.
  void _learn() {
    final type = _type;
    if (type == null) return;
    final entry = _known(type);
    _isComparable = entry?.comparable ?? PriceBookRules.isComparable(type);
    _prices = entry?.competitors ?? const {};
    _pricedKey = _key(type);
    _version++;
  }

  void _changeCost(Money? cost) => setState(() {
    _cost = cost;
    // The client brought it: nothing to charge for the part.
    if (cost != null && cost.isZero && _margin == _auto) {
      _margin = _free;
    } else if (cost != null && !cost.isZero && _margin == _free) {
      _margin = _auto;
    } else {
      return;
    }
    // The cost itself stays as it is being typed.
    _marginVersion++;
  });

  String? _validateQuantity(String? text) {
    final quantity = int.tryParse(text ?? '') ?? 0;
    if (quantity < 1) return 'Indique 1 ou mais.';
    final bought = widget.purchased?.quantity;
    return bought == null || bought == quantity ? null : 'Já comprou $bought. Para mais, junte outra peça.';
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop<LineResult>(
      context,
      LineSaved(
        TechQuoteLineInput(
          id: widget.line?.id ?? widget.newId,
          partType: _type!,
          description: _description.text.trim(),
          model: _model.text.trim(),
          quantity: int.parse(_quantity.text),
          unitCostCents: _cost!,
          margin: _margin,
          isGift: _isGift,
          giftHostId: _isGift ? _host : null,
          isInHand: _origin == _Origin.inHand,
          stockItemId: _stockItemId,
          comparable: _isComparable,
          // The description or the model may have turned it into a part already priced.
          competitors: {if (_key(_type!) != _pricedKey) ...?_known(_type!)?.competitors, ..._prices},
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(pricingProvider);
    final pricing = Pricing(settings);
    final hosts = [...widget.others.where((line) => !line.isGift)];
    final suggestions = widget.line != null
        ? const <TechPriceBookEntry>[]
        : [
            ..._book
                .where((entry) => PriceBookRules.isOfModel(entry, widget.device.category, _model.text))
                .where((entry) => _type == null || entry.partType == _type)
                .take(6),
          ];
    final stockItem = _stockItemId == null ? null : ref.watch(stockProvider).value?.find(_stockItemId)?.value;
    final cost = _cost;
    final isReady = cost != null && (_margin.mode == TechMarginMode.auto || _margin.value != null);
    return FormScaffold(
      title: widget.line == null ? 'Adicionar peça' : 'Editar peça',
      actions: [
        if (widget.line != null)
          IconButton(
            icon: const Icon(Icons.delete_outline),
            tooltip: 'Tirar do orçamento',
            onPressed: () => Navigator.pop<LineResult>(context, const LineRemoved()),
          ),
      ],
      action: TechStrings.save,
      onAction: _save,
      child: Form(
        key: _form,
        child: FormFieldsView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            if (suggestions.isNotEmpty) ...[
              const SectionTitle('Já usadas neste modelo'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final entry in suggestions)
                      ActionChip(label: Text(entry.description), onPressed: () => _choose(entry)),
                  ],
                ),
              ),
            ],
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<TechPartType>(
                    key: ValueKey(('type', _type)),
                    initialValue: _type,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Tipo de peça'),
                    items: [
                      for (final MapEntry(key: type, value: label) in TechStrings.partTypes.entries)
                        DropdownMenuItem(value: type, child: Text(label)),
                    ],
                    onChanged: _changeType,
                    validator: (type) => type == null ? 'Escolha o tipo.' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _description,
                    maxLength: 80,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Descrição',
                      helperText: 'O cliente vê este texto.',
                      counterText: '',
                    ),
                    validator: (text) => (text ?? '').trim().isEmpty ? TechStrings.required : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _model,
                    maxLength: 120,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(labelText: 'Modelo do equipamento', counterText: ''),
                    onEditingComplete: () {
                      setState(_learn);
                      FocusScope.of(context).nextFocus();
                    },
                    validator: (text) => (text ?? '').trim().isEmpty ? TechStrings.required : null,
                  ),
                  const SizedBox(height: 12),
                  if (_origin == _Origin.stock)
                    Text(
                      [
                        if (stockItem != null)
                          stockNote(
                            stockItem,
                            int.tryParse(_quantity.text) ?? 1,
                            taken: widget.taken?.stockItemId == _stockItemId ? widget.taken!.quantity : 0,
                          ),
                        if (cost != null) 'Custo de cada uma: ${PtFormat.money(cost)}, só para si.',
                        if (widget.taken == null) 'Sai do stock quando o cliente aprovar.',
                      ].join(' '),
                    )
                  else if (widget.purchased == null)
                    EuroField(
                      key: ValueKey(('cost', _version)),
                      label: 'Custo de cada uma',
                      helperText: 'Só para si. Trazida pelo cliente: 0.',
                      initialValue: cost,
                      onChanged: _changeCost,
                    )
                  else
                    const Text('Já foi comprada: o custo é o da compra. Corrige-se na reparação.'),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _quantity,
                    maxLength: 2,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(labelText: 'Quantidade', counterText: ''),
                    onChanged: _origin == _Origin.stock ? (_) => setState(() {}) : null,
                    validator: _validateQuantity,
                  ),
                ],
              ),
            ),
            if (widget.purchased == null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: SegmentedButton<_Origin>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: _Origin.toBuy, label: Text('Por comprar')),
                    ButtonSegment(value: _Origin.stock, label: Text('Do stock')),
                    ButtonSegment(value: _Origin.inHand, label: Text('Já a tenho')),
                  ],
                  selected: {_origin},
                  onSelectionChanged: (origins) => unawaited(_changeOrigin(origins.single)),
                ),
              ),
            SwitchListTile(
              title: const Text('Oferta'),
              subtitle: const Text('O cliente vê "Oferta · 0 €"'),
              value: _isGift,
              onChanged: (isGift) => setState(() => _isGift = isGift),
            ),
            if (_isGift)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: hosts.isEmpty
                    ? const Text('Sem outra peça, o custo da oferta sai do seu lucro.')
                    : DropdownButtonFormField<String?>(
                        initialValue: _host,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'O custo passa para'),
                        items: [
                          const DropdownMenuItem(child: Text('A peça mais cara')),
                          for (final host in hosts)
                            DropdownMenuItem(
                              value: host.id,
                              child: Text(host.description, overflow: TextOverflow.ellipsis),
                            ),
                        ],
                        onChanged: (host) => _host = host,
                      ),
              )
            else ...[
              const SectionTitle('Preço ao cliente'),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: _MarginFields(
                  key: ValueKey(('margin', _version, _marginVersion)),
                  margin: _margin,
                  pricing: pricing,
                  onChanged: (margin) => setState(() => _margin = margin),
                ),
              ),
              if (isReady)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Text(
                    'Cada uma: ${TechStrings.euros(pricing.clientUnit(cost, _margin))}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              const SectionTitle('Lojas de referência'),
              SwitchListTile(
                title: const Text('Comparar com as lojas'),
                subtitle: const Text('Desligue nas peças que o serviço delas já inclui, como adesivos'),
                value: _isComparable,
                onChanged: (isComparable) => setState(() => _isComparable = isComparable),
              ),
              if (_isComparable)
                for (final shop in PriceBookRules.activeShops(settings))
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                    child: ShopPriceField(
                      key: ValueKey((shop.id, _version)),
                      shop: shop,
                      price: _prices[shop.id],
                      pricing: settings,
                      onChanged: (price) => _prices = {
                        for (final MapEntry(:key, :value) in _prices.entries)
                          if (key != shop.id) key: value,
                        shop.id: ?price,
                      },
                    ),
                  ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Automatic, by hand or a profile of the settings (RF-TECH-62, 63).
class _MarginFields extends StatefulWidget {
  const _MarginFields({super.key, required this.margin, required this.pricing, required this.onChanged});

  final TechMargin margin;
  final Pricing pricing;
  final ValueChanged<TechMargin> onChanged;

  @override
  State<_MarginFields> createState() => _MarginFieldsState();
}

class _MarginFieldsState extends State<_MarginFields> {
  static const _modes = {
    TechMarginMode.auto: 'Margem automática',
    TechMarginMode.percent: 'Percentagem sobre o custo',
    TechMarginMode.amount: 'Valor sobre o custo',
    TechMarginMode.price: 'Preço exato',
  };

  late TechMargin _margin = widget.margin;

  void _set(TechMargin margin) {
    setState(() => _margin = margin);
    widget.onChanged(margin);
  }

  @override
  Widget build(BuildContext context) {
    final profiles = widget.pricing.settings.marginProfiles;
    final profile = profiles.where((profile) => profile.id == _margin.profileId).firstOrNull;
    final mode = _margin.mode;
    final value = _margin.value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<Object>(
          initialValue: profile ?? mode,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Margem'),
          items: [
            for (final MapEntry(key: mode, value: label) in _modes.entries)
              DropdownMenuItem(value: mode, child: Text(label)),
            for (final profile in profiles)
              DropdownMenuItem(
                value: profile,
                child: Text(profile.name, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (choice) => _set(switch (choice) {
            TechMarginProfile(:final id, :final mode, :final value) => TechMargin(
              mode: mode == TechMarginProfileMode.percent ? TechMarginMode.percent : TechMarginMode.amount,
              value: value,
              profileId: id,
            ),
            final TechMarginMode mode => TechMargin(mode: mode),
            _ => _margin,
          }),
        ),
        if (profile == null && mode != TechMarginMode.auto) ...[
          const SizedBox(height: 12),
          if (mode == TechMarginMode.percent)
            PercentField(
              label: 'Percentagem',
              initialValue: value,
              onChanged: (value) => _set(TechMargin(mode: mode, value: value)),
            )
          else
            EuroField(
              key: ValueKey(mode),
              label: mode == TechMarginMode.amount ? 'Valor a somar' : 'Preço de cada uma',
              initialValue: value == null ? null : Money(value),
              onChanged: (value) => _set(TechMargin(mode: mode, value: value?.cents)),
              validator: (value) => mode == TechMarginMode.price && !widget.pricing.isWholeEuros(value)
                  ? 'O preço tem de ser em euros inteiros.'
                  : null,
            ),
        ],
      ],
    );
  }
}
