import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/strings.dart';
import '../../app/widgets/section_title.dart';
import '../../app/widgets/shop_price_field.dart';

/// Rules of the quotes that the owner changes on the phone (RF-TECH-24, 63, 65). The brackets keep
/// their defaults.
class PricingPage extends ConsumerStatefulWidget {
  const PricingPage({super.key});

  @override
  ConsumerState<PricingPage> createState() => _PricingPageState();
}

class _PricingPageState extends ConsumerState<PricingPage> {
  final _form = GlobalKey<FormState>();
  late final TechPricing _before = ref.read(pricingProvider);
  late Money? _labor = _before.defaultLaborCents;
  late Money? _minProfit = _before.minProfitCents;
  late final _days = TextEditingController(text: '${_before.referenceStaleAfterDays}');
  late final _shops = [
    for (final shop in _before.referenceShops) (shop: shop, name: TextEditingController(text: shop.name)),
  ];
  late List<TechMarginProfile> _profiles = _before.marginProfiles;

  @override
  void dispose() {
    _days.dispose();
    for (final (shop: _, :name) in _shops) {
      name.dispose();
    }
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    ref.read(setPricingProvider)(
      _before.copyWith(
        defaultLaborCents: _labor,
        minProfitCents: _minProfit,
        referenceStaleAfterDays: int.parse(_days.text),
        referenceShops: [for (final (:shop, :name) in _shops) shop.copyWith(name: name.text.trim())],
        marginProfiles: _profiles,
      ),
    );
    context.pop();
  }

  Future<void> _editProfile([TechMarginProfile? profile]) async {
    final edited = await showDialog<TechMarginProfile>(
      context: context,
      builder: (context) => _ProfileDialog(profile ?? _new()),
    );
    if (edited == null || !mounted) return;
    setState(() => _profiles = [..._profiles.where((other) => other.id != edited.id), edited]);
  }

  static TechMarginProfile _new() => TechMarginProfile(
    id: 'p${DateTime.now().millisecondsSinceEpoch}',
    name: '',
    mode: TechMarginProfileMode.percent,
    value: 0,
  );

  @override
  Widget build(BuildContext context) => FormScaffold(
    title: 'Orçamentos',
    action: TechStrings.save,
    onAction: _save,
    child: Form(
      key: _form,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          const SectionTitle('Valores'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Column(
              children: [
                EuroField(label: 'Mão de obra de partida', initialValue: _labor, onChanged: (labor) => _labor = labor),
                const SizedBox(height: 12),
                EuroField(
                  label: 'Lucro mínimo',
                  helperText: 'O ajuste à concorrência nunca desce o total abaixo dele.',
                  initialValue: _minProfit,
                  onChanged: (profit) => _minProfit = profit,
                ),
              ],
            ),
          ),
          const SectionTitle('Lojas de referência'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Column(
              children: [
                for (final (index, (shop: _, :name)) in _shops.indexed) ...[
                  TextFormField(
                    controller: name,
                    maxLength: 40,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(labelText: 'Nome da loja ${index + 1}', counterText: ''),
                    validator: (text) => (text ?? '').trim().isEmpty ? TechStrings.required : null,
                  ),
                  const SizedBox(height: 12),
                ],
                TextFormField(
                  controller: _days,
                  maxLength: 4,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: 'Dias até um preço ficar desatualizado',
                    counterText: '',
                  ),
                  validator: (text) => switch (int.tryParse(text ?? '') ?? 0) {
                    >= 1 && <= 3650 => null,
                    _ => 'Indique entre 1 e 3650 dias.',
                  },
                ),
              ],
            ),
          ),
          const SectionTitle('Perfis de margem'),
          for (final profile in _profiles)
            ListTile(
              title: Text(profile.name),
              subtitle: Text(
                profile.mode == TechMarginProfileMode.percent
                    ? '${TechStrings.percent(profile.value)} sobre o custo'
                    : '${PtFormat.money(Money(profile.value))} sobre o custo',
              ),
              trailing: IconButton(
                icon: const Icon(Icons.delete_outline),
                tooltip: 'Eliminar ${profile.name}',
                onPressed: () => setState(() => _profiles = [..._profiles.where((other) => other != profile)]),
              ),
              onTap: () => _editProfile(profile),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton.icon(
                onPressed: _profiles.length < 50 ? _editProfile : null,
                icon: const Icon(Icons.add),
                label: const Text('Novo perfil'),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _ProfileDialog extends StatefulWidget {
  const _ProfileDialog(this.profile);

  final TechMarginProfile profile;

  @override
  State<_ProfileDialog> createState() => _ProfileDialogState();
}

class _ProfileDialogState extends State<_ProfileDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.profile.name);
  late TechMarginProfileMode _mode = widget.profile.mode;
  late int? _value = widget.profile.value == 0 ? null : widget.profile.value;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Perfil de margem'),
    scrollable: true,
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: _name,
            autofocus: widget.profile.name.isEmpty,
            maxLength: 40,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Nome', hintText: 'Ecrã aftermarket', counterText: ''),
            validator: (text) => (text ?? '').trim().isEmpty ? TechStrings.required : null,
          ),
          const SizedBox(height: 12),
          SegmentedButton<TechMarginProfileMode>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: TechMarginProfileMode.percent, label: Text('%')),
              ButtonSegment(value: TechMarginProfileMode.amount, label: Text('€')),
            ],
            selected: {_mode},
            onSelectionChanged: (mode) => setState(() {
              _mode = mode.single;
              _value = null;
            }),
          ),
          const SizedBox(height: 12),
          if (_mode == TechMarginProfileMode.percent)
            PercentField(label: 'Percentagem', initialValue: _value, onChanged: (value) => _value = value)
          else
            EuroField(
              label: 'Valor a somar',
              initialValue: _value == null ? null : Money(_value!),
              onChanged: (value) => _value = value?.cents,
            ),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text(CoreStrings.cancel)),
      FilledButton(
        onPressed: () {
          if (!_form.currentState!.validate()) return;
          Navigator.pop(context, widget.profile.copyWith(name: _name.text.trim(), mode: _mode, value: _value));
        },
        child: const Text(TechStrings.save),
      ),
    ],
  );
}
