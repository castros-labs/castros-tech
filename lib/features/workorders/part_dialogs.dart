import 'dart:async';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/strings.dart';
import '../../app/widgets/date_field.dart';
import '../../app/widgets/stock_picker.dart';
import '../../domain/parts/part_rules.dart';

/// The day a part arrived: the supplier warranty starts on it (RF-TECH-18).
class ArrivalDialog extends StatefulWidget {
  const ArrivalDialog(this.part, {super.key});

  final TechPart part;

  @override
  State<ArrivalDialog> createState() => _ArrivalDialogState();
}

class _ArrivalDialogState extends State<ArrivalDialog> {
  LisbonDate _on = today();

  @override
  Widget build(BuildContext context) {
    final until = PartRules.warrantyUntil(_on, widget.part.warranty);
    return AlertDialog(
      title: Text('Chegou: ${TechStrings.partName(widget.part)}'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DateField(
            label: 'Chegou a',
            value: _on,
            first: widget.part.orderedOn,
            onChanged: (on) => setState(() => _on = on),
          ),
          Text(until == null ? 'Sem garantia do fornecedor.' : 'Garantia do fornecedor até ${PtFormat.date(until)}.'),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text(CoreStrings.cancel)),
        FilledButton(onPressed: () => Navigator.pop(context, _on), child: const Text(TechStrings.save)),
      ],
    );
  }
}

/// A part outside the quote: a fault found later, or one replaced in warranty.
class ExtraPartDialog extends ConsumerStatefulWidget {
  const ExtraPartDialog(this.device, {required this.canQuote, super.key});

  final TechDeviceSnapshot device;

  /// A repair that is ready or in warranty takes no new quote.
  final bool canQuote;

  @override
  ConsumerState<ExtraPartDialog> createState() => _ExtraPartDialogState();
}

class _ExtraPartDialogState extends ConsumerState<ExtraPartDialog> {
  final _form = GlobalKey<FormState>();
  final _description = TextEditingController();
  final _quantity = TextEditingController(text: '1');
  TechPartType? _type;
  Money? _cost;
  Doc<TechStockItem>? _item;

  @override
  void dispose() {
    _description.dispose();
    _quantity.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final item = await pickFromStock(context, model: TechStrings.snapshotName(widget.device));
    if (item != null && mounted) setState(() => _item = item);
  }

  void _changeType(TechPartType? type) {
    // A description still as proposed follows the type.
    if (_description.text.trim().isEmpty || _description.text == TechStrings.partTypes[_type]) {
      _description.text = type == TechPartType.other ? '' : TechStrings.partTypes[type] ?? '';
    }
    _type = type;
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop<ExtraDraft>(context, (
      type: _item?.value.partType ?? _type!,
      description: _item?.value.description ?? _description.text.trim(),
      model: TechStrings.snapshotName(widget.device),
      quantity: int.parse(_quantity.text),
      unitCost: _item?.value.avgUnitCostCents ?? _cost!,
      stockItemId: _item?.id,
    ));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Adicionar peça'),
    scrollable: true,
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.canQuote
                ? 'Fica fora do orçamento: é um custo seu. Para a cobrar, emita um orçamento novo.'
                : 'É um custo seu: não é cobrada ao cliente.',
          ),
          const SizedBox(height: 16),
          if (_item case final item?) ...[
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.inventory_2_outlined),
              title: Text(TechStrings.stockItem(item.value)),
              subtitle: Text(stockNote(item.value, int.tryParse(_quantity.text) ?? 1)),
              trailing: IconButton(
                icon: const Icon(Icons.close),
                tooltip: 'Não é do stock',
                onPressed: () => setState(() => _item = null),
              ),
            ),
          ] else ...[
            OutlinedButton.icon(
              onPressed: () => unawaited(_pick()),
              icon: const Icon(Icons.inventory_2_outlined),
              label: const Text('Escolher do stock'),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<TechPartType>(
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
              decoration: const InputDecoration(labelText: 'Descrição', counterText: ''),
              validator: (text) => (text ?? '').trim().isEmpty ? TechStrings.required : null,
            ),
            const SizedBox(height: 12),
            EuroField(label: 'Custo de cada uma', onChanged: (cost) => _cost = cost),
          ],
          const SizedBox(height: 12),
          TextFormField(
            controller: _quantity,
            maxLength: 2,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(labelText: 'Quantidade', counterText: ''),
            onChanged: (_) => setState(() {}),
            validator: (text) => (int.tryParse(text ?? '') ?? 0) < 1 ? 'Indique 1 ou mais.' : null,
          ),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text(CoreStrings.cancel)),
      FilledButton(onPressed: _save, child: const Text(TechStrings.save)),
    ],
  );
}

/// The other parts that an invoice is of.
class InvoicePartsDialog extends StatefulWidget {
  const InvoicePartsDialog(this.parts, {super.key, required this.suggested});

  final List<Doc<TechPart>> parts;
  final List<String> suggested;

  @override
  State<InvoicePartsDialog> createState() => _InvoicePartsDialogState();
}

class _InvoicePartsDialogState extends State<InvoicePartsDialog> {
  late final Set<String> _chosen = {
    for (final part in widget.parts)
      if (widget.suggested.contains(part.id)) part.id,
  };

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Também é a fatura destas peças?'),
    contentPadding: const EdgeInsets.symmetric(vertical: 16),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final part in widget.parts)
            CheckboxListTile(
              title: Text(TechStrings.partName(part.value)),
              subtitle: Text(
                ['Comprada a ${PtFormat.date(part.value.orderedOn!)}', ?part.value.supplierName].join(' · '),
              ),
              value: _chosen.contains(part.id),
              onChanged: (isChosen) => setState(() => isChosen! ? _chosen.add(part.id) : _chosen.remove(part.id)),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text(CoreStrings.cancel)),
      FilledButton(onPressed: () => Navigator.pop(context, _chosen), child: const Text('Continuar')),
    ],
  );
}
