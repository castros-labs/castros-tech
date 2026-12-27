import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/strings.dart';
import '../../app/widgets/form_fields_view.dart';
import '../../app/widgets/section_title.dart';
import '../../domain/parts/closure_rules.dart';
import '../../domain/parts/part_rules.dart';
import 'shipment_fields.dart';

enum _Destination { keep, giveBack }

/// The destination of the bought parts of a cancelled work order, with what it all costs (RF-TECH-13, 70).
class DestinationsPage extends ConsumerStatefulWidget {
  const DestinationsPage(this.order, this.parts, {super.key, required this.action, required this.claimed});

  final TechWorkOrder order;
  final List<Doc<TechPart>> parts;
  final String action;

  /// Parts whose claim says what happens to them.
  final Set<String> claimed;

  @override
  ConsumerState<DestinationsPage> createState() => _DestinationsPageState();
}

class _DestinationsPageState extends ConsumerState<DestinationsPage> {
  final _form = GlobalKey<FormState>();
  late final _bought = [
    for (final part in PartRules.current(widget.parts))
      if (PartRules.isUndecided(part.value) && !widget.claimed.contains(part.id)) part,
  ];
  final _chosen = <String, _Destination>{};

  /// By supplier, and by part once it goes on its own.
  final _shipments = <String, ShipmentInput>{};
  final _alone = <String>{};
  bool _noneChosen = false;

  String _shipmentKey(Doc<TechPart> part) =>
      _alone.contains(part.id) ? 'part ${part.id}' : 'from ${part.value.supplierId}';

  Map<String, List<Doc<TechPart>>> get _returned {
    final groups = <String, List<Doc<TechPart>>>{};
    for (final part in _bought) {
      if (_chosen[part.id] == _Destination.giveBack) (groups[_shipmentKey(part)] ??= []).add(part);
    }
    return groups;
  }

  ShipmentInput _input(String key, TechPart part) =>
      _shipments[key] ??= ShipmentInput(supplierId: part.supplierId, supplierName: part.supplierName);

  static Money _cost(List<Doc<TechPart>> parts) => Money.sum(parts.map((part) => PartRules.cost(part.value)));

  Destinations get _destinations => (
    keep: {
      for (final MapEntry(key: id, value: destination) in _chosen.entries)
        if (destination == _Destination.keep) id,
    },
    returns: [
      for (final MapEntry(:key, value: parts) in _returned.entries)
        _input(key, parts.first.value).draft([for (final part in parts) part.id], cost: _cost(parts)),
    ],
  );

  void _choose(Iterable<Doc<TechPart>> parts, _Destination? destination) => setState(() {
    _noneChosen = false;
    for (final part in parts) {
      destination == null ? _chosen.remove(part.id) : _chosen[part.id] = destination;
      if (destination != _Destination.giveBack) _alone.remove(part.id);
    }
  });

  void _save() {
    final isValid = _form.currentState!.validate();
    setState(() => _noneChosen = _chosen.isEmpty);
    if (isValid && !_noneChosen) Navigator.pop<Destinations>(context, _destinations);
  }

  @override
  Widget build(BuildContext context) {
    final returned = _returned;
    final theme = Theme.of(context);
    return FormScaffold(
      title: 'Destino das peças',
      actions: [
        TextButton(
          onPressed: () => Navigator.pop<Destinations>(context, ClosureRules.later),
          child: const Text('Decidir depois'),
        ),
      ],
      action: widget.action,
      onAction: _save,
      child: Form(
        key: _form,
        child: FormFieldsView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text('O que faz a cada peça que comprou? As que deixar em branco ficam por decidir.'),
            ),
            if (_bought.length > 1)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Wrap(
                  spacing: 8,
                  children: [
                    ActionChip(
                      label: const Text('Guardar todas'),
                      onPressed: () => _choose(_bought, _Destination.keep),
                    ),
                    ActionChip(
                      label: const Text('Devolver todas'),
                      onPressed: () => _choose(_bought, _Destination.giveBack),
                    ),
                  ],
                ),
              ),
            for (final part in _bought) ...[
              const SizedBox(height: 8),
              ListTile(
                title: Text(TechStrings.partName(part.value)),
                subtitle: Text(
                  [
                    [PtFormat.money(PartRules.cost(part.value)), ?part.value.supplierName].join(' · '),
                    if (part.value.state == TechPartState.ordered)
                      _chosen[part.id] == _Destination.keep
                          ? 'A caminho: entra no stock quando tocar em "Chegou"'
                          : 'Ainda a caminho',
                  ].join('\n'),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: SegmentedButton<_Destination>(
                  emptySelectionAllowed: true,
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                      value: _Destination.keep,
                      label: Text('Guardar em inventário', textAlign: TextAlign.center),
                    ),
                    ButtonSegment(
                      value: _Destination.giveBack,
                      label: Text('Devolver ao fornecedor', textAlign: TextAlign.center),
                    ),
                  ],
                  selected: {?_chosen[part.id]},
                  onSelectionChanged: (chosen) => _choose([part], chosen.firstOrNull),
                ),
              ),
            ],
            if (_noneChosen)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Text(
                  'Escolha o destino de alguma peça, ou toque em "Decidir depois".',
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            for (final MapEntry(:key, value: parts) in returned.entries) ...[
              SectionTitle(
                'Devolução${switch (parts.first.value.supplierName) {
                  final name? => ' a $name',
                  null => '',
                }}',
              ),
              if (parts.length > 1 || returned.length > 1)
                for (final part in parts)
                  ListTile(
                    title: Text(TechStrings.partName(part.value)),
                    trailing: parts.length > 1
                        ? TextButton(
                            onPressed: () => setState(() => _alone.add(part.id)),
                            child: const Text('Enviar à parte'),
                          )
                        : _alone.contains(part.id)
                        ? TextButton(
                            onPressed: () => setState(() => _alone.remove(part.id)),
                            child: const Text('Juntar'),
                          )
                        : null,
                  ),
              Padding(
                key: ValueKey(key),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: ShipmentFields(
                  _input(key, parts.first.value),
                  cost: _cost(parts),
                  onChanged: () => setState(() {}),
                ),
              ),
            ],
            const SectionTitle('Prejuízo'),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    TechStrings.lossBreakdown(
                      ClosureRules.preview(widget.order, widget.parts, _destinations.returns, claimed: widget.claimed),
                    ),
                    style: theme.textTheme.titleMedium,
                  ),
                  Text(
                    'Peças + portes pagos + portes da devolução − reembolsos. Só para si.',
                    style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
