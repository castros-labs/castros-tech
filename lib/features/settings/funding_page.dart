import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/strings.dart';
import '../../app/widgets/section_title.dart';
import '../../domain/payments/funding_rules.dart';

/// Where the money of the repairs goes to and comes from (RF-TECH-32).
class FundingPage extends ConsumerStatefulWidget {
  const FundingPage({super.key});

  @override
  ConsumerState<FundingPage> createState() => _FundingPageState();
}

class _FundingPageState extends ConsumerState<FundingPage> {
  static const _max = 20;

  final _form = GlobalKey<FormState>();
  late final Funding _before = ref.read(fundingProvider);

  /// A new one has no key until it is saved with its name.
  late final _sources = [
    for (final source in _before.sources) (key: source.key, label: TextEditingController(text: source.label)),
  ];
  late final Map<TechPaymentMethod, TextEditingController?> _methods = {
    for (final method in TechPaymentMethod.values)
      method: _sources.where((source) => source.key == FundingRules.keyOf(_before.methods, method)).firstOrNull?.label,
  };
  final _removed = <TextEditingController>[];

  @override
  void dispose() {
    for (final label in [..._sources.map((source) => source.label), ..._removed]) {
      label.dispose();
    }
    super.dispose();
  }

  void _remove(({String key, TextEditingController label}) source) => setState(() {
    _sources.remove(source);
    // Still on screen until the next frame.
    _removed.add(source.label);
    for (final method in TechPaymentMethod.values) {
      if (_methods[method] == source.label) _methods[method] = null;
    }
  });

  void _save() {
    if (!_form.currentState!.validate()) return;
    final keys = <TextEditingController, String>{};
    for (final (:key, :label) in _sources) {
      keys[label] = key.isNotEmpty
          ? key
          : FundingRules.newKey(label.text, {..._sources.map((source) => source.key), ...keys.values});
    }
    String keyOf(TechPaymentMethod method) => keys[_methods[method]]!;
    ref.read(setFundingProvider)((
      sources: [
        for (final source in _sources) TechFundingSource(key: keys[source.label]!, label: source.label.text.trim()),
      ],
      methods: TechMethodFunding(
        cash: keyOf(TechPaymentMethod.cash),
        mbway: keyOf(TechPaymentMethod.mbway),
        transfer: keyOf(TechPaymentMethod.transfer),
      ),
    ));
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final used = FundingRules.used((ref.watch(workOrdersProvider).value?.docs ?? const []).map((order) => order.value));
    return FormScaffold(
      title: 'Origens de dinheiro',
      action: TechStrings.save,
      onAction: _save,
      child: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Text(
                'Onde entra e de onde sai o dinheiro das reparações. São só nomes: a conta de cada um escolhe-se na '
                'app Finance.',
              ),
            ),
            const SectionTitle('Origens'),
            for (final source in _sources)
              Padding(
                key: ObjectKey(source.label),
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: source.label,
                        maxLength: 40,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(
                          labelText: 'Nome',
                          counterText: '',
                          helperText: used.contains(source.key) ? 'Já usada: não pode ser removida.' : null,
                          helperMaxLines: 2,
                        ),
                        // The lists below show the new name.
                        onChanged: (_) => setState(() {}),
                        validator: (text) => (text ?? '').trim().isEmpty
                            ? TechStrings.required
                            : _sources.any(
                                (other) =>
                                    other.label != source.label &&
                                    normalizeText(other.label.text) == normalizeText(text!),
                              )
                            ? 'Já existe uma origem com este nome.'
                            : null,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline),
                      tooltip: 'Remover ${source.label.text}',
                      onPressed: _sources.length > 1 && !used.contains(source.key) ? () => _remove(source) : null,
                    ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: OutlinedButton.icon(
                  onPressed: _sources.length < _max
                      ? () => setState(() => _sources.add((key: '', label: TextEditingController())))
                      : null,
                  icon: const Icon(Icons.add),
                  label: const Text('Nova origem'),
                ),
              ),
            ),
            const SectionTitle('Onde entra cada método'),
            for (final MapEntry(key: method, value: label) in TechStrings.paymentMethods.entries)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: DropdownButtonFormField<TextEditingController>(
                  // Chosen again from the start when its source is removed.
                  key: ValueKey((method, _methods[method])),
                  initialValue: _methods[method],
                  isExpanded: true,
                  decoration: InputDecoration(labelText: label),
                  items: [
                    for (final source in _sources)
                      DropdownMenuItem(
                        value: source.label,
                        child: Text(
                          source.label.text.trim().isEmpty ? 'Origem sem nome' : source.label.text.trim(),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (source) => setState(() => _methods[method] = source),
                  validator: (source) => source == null ? 'Escolha a origem.' : null,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
