import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/strings.dart';
import '../../app/widgets/date_field.dart';
import '../../domain/workorders/work_order_rules.dart';

/// Frame of the dialogs that ask for what a change of state needs. [onSave] returns null while
/// something is missing.
class _ChangeDialog extends StatelessWidget {
  const _ChangeDialog({required this.title, required this.action, required this.onSave, required this.children});

  final String title;
  final String action;
  final StatusChange? Function() onSave;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(title),
    scrollable: true,
    content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text(CoreStrings.cancel)),
      FilledButton(
        onPressed: () {
          if (onSave() case final change?) Navigator.pop(context, change);
        },
        child: Text(action),
      ),
    ],
  );
}

class _ResolutionField extends StatelessWidget {
  const _ResolutionField(this.controller, {this.autofocus = false});

  final TextEditingController controller;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: controller,
    autofocus: autofocus,
    maxLength: 2000,
    minLines: 2,
    maxLines: 6,
    textCapitalization: TextCapitalization.sentences,
    decoration: const InputDecoration(labelText: 'Resolução: o que foi feito', counterText: ''),
    validator: (text) => (text ?? '').trim().isEmpty ? TechStrings.required : null,
  );
}

/// Why it goes one step back.
class ReasonDialog extends StatefulWidget {
  const ReasonDialog(this.to, {super.key});

  final WoStatus to;

  @override
  State<ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<ReasonDialog> {
  final _form = GlobalKey<FormState>();
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _ChangeDialog(
    title: 'Voltar a ${TechStrings.statuses[widget.to]}?',
    action: 'Voltar',
    onSave: () => _form.currentState!.validate() ? StatusChange(widget.to, note: _reason.text) : null,
    children: [
      Form(
        key: _form,
        child: TextFormField(
          controller: _reason,
          autofocus: true,
          maxLength: 200,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Motivo', counterText: ''),
          validator: (text) => (text ?? '').trim().isEmpty ? TechStrings.required : null,
        ),
      ),
    ],
  );
}

/// What was done, before "Pronta".
class ResolutionDialog extends StatefulWidget {
  const ResolutionDialog({super.key});

  @override
  State<ResolutionDialog> createState() => _ResolutionDialogState();
}

class _ResolutionDialogState extends State<ResolutionDialog> {
  final _form = GlobalKey<FormState>();
  final _resolution = TextEditingController();

  @override
  void dispose() {
    _resolution.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _ChangeDialog(
    title: 'Marcar como Pronta',
    action: 'Pronta',
    onSave: () => _form.currentState!.validate() ? StatusChange(WoStatus.ready, resolution: _resolution.text) : null,
    children: [Form(key: _form, child: _ResolutionField(_resolution, autofocus: true))],
  );
}

/// "Concluída" is always cancelled, with a reason (RF-TECH-13).
class ClosureDialog extends StatefulWidget {
  const ClosureDialog({super.key, this.reason, this.hasBought = false, this.hasStock = false});

  final TechClosureReason? reason;

  /// Parts were bought for it: their destination is asked next.
  final bool hasBought;

  /// Parts were taken from the stock: they go back by themselves.
  final bool hasStock;

  @override
  State<ClosureDialog> createState() => _ClosureDialogState();
}

class _ClosureDialogState extends State<ClosureDialog> {
  final _form = GlobalKey<FormState>();
  final _note = TextEditingController();
  late TechClosureReason? _reason = widget.reason;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _ChangeDialog(
    title: 'Concluir como cancelada',
    action: widget.hasBought ? 'Continuar' : 'Concluir',
    onSave: () => _form.currentState!.validate()
        ? StatusChange(
            WoStatus.closed,
            closureReason: _reason,
            // Also in the history, which stays when it is reopened.
            note: _reason == TechClosureReason.other ? _note.text : TechStrings.closureReasons[_reason],
          )
        : null,
    children: [
      const Text('Terminou sem reparação. O orçamento é gratuito e nada é cobrado.'),
      if (widget.hasStock) ...[const SizedBox(height: 8), const Text('As peças do stock voltam ao stock.')],
      if (widget.hasBought) ...[const SizedBox(height: 8), const Text('A seguir, diz o destino das peças compradas.')],
      const SizedBox(height: 16),
      Form(
        key: _form,
        child: Column(
          children: [
            DropdownButtonFormField<TechClosureReason>(
              initialValue: _reason,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Motivo'),
              items: [
                for (final MapEntry(key: reason, value: label) in TechStrings.closureReasons.entries)
                  DropdownMenuItem(
                    value: reason,
                    child: Text(label, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (reason) => setState(() => _reason = reason),
              validator: (reason) => reason == null ? 'Escolha o motivo.' : null,
            ),
            if (_reason == TechClosureReason.other) ...[
              const SizedBox(height: 12),
              TextFormField(
                controller: _note,
                maxLength: 200,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Qual?',
                  helperText: TechStrings.noPersonalData,
                  helperMaxLines: 2,
                  counterText: '',
                ),
                validator: (text) => (text ?? '').trim().isEmpty ? TechStrings.required : null,
              ),
            ],
          ],
        ),
      ),
    ],
  );
}

/// Day the client accepted the quote.
class ApprovalDialog extends StatefulWidget {
  const ApprovalDialog(this.quote, {super.key, this.to, this.shortages = const []});

  final TechQuote quote;
  final WoStatus? to;

  /// What the stock does not have enough of.
  final List<String> shortages;

  @override
  State<ApprovalDialog> createState() => _ApprovalDialogState();
}

class _ApprovalDialogState extends State<ApprovalDialog> {
  late LisbonDate _on = today();

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('O cliente aprovou'),
    scrollable: true,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Orçamento de ${TechStrings.euros(widget.quote.totalCents)}. '
          '${widget.quote.lines.isEmpty ? 'O valor fica' : 'O valor e os preços das peças ficam'} fechados.',
        ),
        if (widget.to case final to?) Text('A reparação passa a ${TechStrings.statuses[to]}.'),
        for (final shortage in widget.shortages) ...[const SizedBox(height: 8), Text(shortage)],
        const SizedBox(height: 8),
        DateField(
          label: 'Aprovado a',
          value: _on,
          first: widget.quote.sentOn,
          onChanged: (on) => setState(() => _on = on),
        ),
      ],
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text(CoreStrings.cancel)),
      FilledButton(onPressed: () => Navigator.pop(context, _on), child: const Text('Aprovado')),
    ],
  );
}

/// Price and day of the delivery, and what happens to the warranty (RF-TECH-14, 15). After a return
/// in warranty nothing is charged: it asks whether a part was replaced instead.
class DeliveryDialog extends StatefulWidget {
  const DeliveryDialog(this.order, {super.key});

  final TechWorkOrder order;

  @override
  State<DeliveryDialog> createState() => _DeliveryDialogState();
}

class _DeliveryDialogState extends State<DeliveryDialog> {
  final _form = GlobalKey<FormState>();
  late final _resolution = TextEditingController(text: widget.order.resolution);
  late final _isRework = widget.order.deliveredOn != null;
  late final _needsResolution = (widget.order.resolution ?? '').isEmpty;
  late Money? _price = widget.order.finalPriceCents;
  late LisbonDate _on = today();
  bool? _partReplaced;

  @override
  void dispose() {
    _resolution.dispose();
    super.dispose();
  }

  String get _warranty {
    final warranty = widget.order.repairWarranty;
    if (!warranty.enabled) return 'Sem garantia da reparação.';
    if (_isRework && _partReplaced == null) return 'Garantia atual até ${PtFormat.date(warranty.until!)}.';
    final until = !_isRework || _partReplaced! ? WorkOrderRules.startWarranty(warranty, _on).until : warranty.until;
    return until == null ? 'Sem garantia da reparação.' : 'Garantia até ${PtFormat.date(until)}.';
  }

  StatusChange? _save() => _form.currentState!.validate()
      ? StatusChange(
          WoStatus.delivered,
          resolution: _needsResolution ? _resolution.text : null,
          finalPrice: _isRework ? null : _price,
          deliveredOn: _on,
          partReplaced: _partReplaced ?? false,
        )
      : null;

  @override
  Widget build(BuildContext context) => _ChangeDialog(
    title: _isRework ? 'Entregar outra vez' : 'Entregar',
    action: 'Entregar',
    onSave: _save,
    children: [
      Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_needsResolution) ...[_ResolutionField(_resolution), const SizedBox(height: 12)],
            if (_isRework)
              FormField<bool>(
                autovalidateMode: AutovalidateMode.onUserInteraction,
                validator: (_) => _partReplaced == null ? 'Responda para calcular a garantia.' : null,
                builder: (field) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('Foi substituída alguma peça?'),
                    const SizedBox(height: 8),
                    SegmentedButton<bool>(
                      emptySelectionAllowed: true,
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: false, label: Text('Não')),
                        ButtonSegment(value: true, label: Text('Sim')),
                      ],
                      selected: {?_partReplaced},
                      onSelectionChanged: (answer) {
                        setState(() => _partReplaced = answer.firstOrNull);
                        field.didChange(_partReplaced);
                      },
                    ),
                    if (field.hasError)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(field.errorText!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                      ),
                  ],
                ),
              )
            else
              FinalPriceField(initialValue: _price, onChanged: (price) => _price = price, autofocus: !_needsResolution),
          ],
        ),
      ),
      DateField(
        label: 'Data de entrega',
        value: _on,
        // Never before it came in, nor before the delivery it returned from.
        first: widget.order.deliveredOn ?? widget.order.receivedOn,
        onChanged: (on) => setState(() => _on = on),
      ),
      Text(_warranty),
    ],
  );
}

class FinalPriceField extends StatelessWidget {
  const FinalPriceField({super.key, required this.initialValue, required this.onChanged, this.autofocus = false});

  final Money? initialValue;
  final ValueChanged<Money?> onChanged;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => EuroField(
    label: 'Valor final',
    helperText: 'Múltiplo de 5 €. Sem custos: 0.',
    initialValue: initialValue,
    autofocus: autofocus,
    onChanged: onChanged,
    validator: (price) => WorkOrderRules.isMultipleOf5(price) ? null : 'O valor tem de ser múltiplo de 5 €.',
  );
}
