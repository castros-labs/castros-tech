import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/strings.dart';
import '../../app/widgets/date_field.dart';
import '../../app/widgets/feedback.dart';
import '../../app/widgets/form_fields_view.dart';
import '../../app/widgets/funding_field.dart';
import '../../app/widgets/invoices.dart';
import '../../app/widgets/section_title.dart';
import '../../app/widgets/supplier_field.dart';
import '../../domain/files/invoice_rules.dart';
import '../../domain/stock/stock_rules.dart';

/// "Entrada": units bought to have at home (RF-TECH-20), of a new item or of [itemId].
class LotPage extends ConsumerStatefulWidget {
  const LotPage({super.key, this.itemId});

  final String? itemId;

  @override
  ConsumerState<LotPage> createState() => _LotPageState();
}

class _LotPageState extends ConsumerState<LotPage> {
  final _form = GlobalKey<FormState>();
  final _description = TextEditingController();
  final _model = TextEditingController();
  final _quantity = TextEditingController();
  DeviceCategory _category = DeviceCategory.phone;
  TechPartType? _type;
  Money? _total;
  LisbonDate _boughtOn = today();
  String? _supplierId;
  String? _supplierName;
  String? _funding;
  late final InvoiceDrafts _invoices;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _invoices = InvoiceDrafts(ref.read(invoicesProvider));
  }

  @override
  void dispose() {
    _invoices.dispose();
    _description.dispose();
    _model.dispose();
    _quantity.dispose();
    super.dispose();
  }

  void _changeType(TechPartType? type) => setState(() {
    // A description still as proposed follows the type.
    if (_description.text.trim().isEmpty || _description.text == TechStrings.partTypes[_type]) {
      _description.text = type == TechPartType.other ? '' : TechStrings.partTypes[type] ?? '';
    }
    _type = type;
  });

  StockPart? _part(TechStockItem? item) {
    if (item != null) {
      return (category: item.category, model: item.model ?? '', type: item.partType, description: item.description);
    }
    final type = _type;
    return type == null
        ? null
        : (category: _category, model: _model.text.trim(), type: type, description: _description.text.trim());
  }

  Future<void> _save(TechStockItem? item) async {
    if (!_form.currentState!.validate() || _invoices.isWorking || _isSaving) return;
    _isSaving = true;
    late final ({String itemId, String movementId}) lot;
    final saved = await attempt(
      context,
      () async => lot = ref.read(stockActionsProvider).buy(ref.read(stockProvider).value, (
        part: _part(item)!,
        quantity: int.parse(_quantity.text),
        total: _total!,
        boughtOn: _boughtOn,
        supplierId: _supplierId,
        supplierName: _supplierName,
        fundingKey: FundingField.stored(_funding),
      )),
    );
    if (!mounted) return;
    if (!saved) {
      _isSaving = false;
      return;
    }
    final purchase = Purchase.lot(lot.itemId, lot.movementId, _boughtOn);
    final isKept = await keepInvoices(ref, purchase, _invoices.take());
    if (!mounted) return;
    showMessage(context, isKept ? 'Entrada registada' : 'Entrada registada. ${TechStrings.invoiceNotStored}');
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final items = ref.watch(stockProvider).value;
    final item = widget.itemId == null ? null : items?.find(widget.itemId)?.value;
    final part = _part(item);
    final known = item != null || part == null ? null : items?.find(StockRules.itemId(part))?.value;
    final quantity = int.tryParse(_quantity.text) ?? 0;
    final total = _total;
    const gap = SizedBox(height: 12);
    return FormScaffold(
      title: 'Entrada',
      action: TechStrings.save,
      onAction: () => _save(item),
      child: Form(
        key: _form,
        child: FormFieldsView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            const SectionTitle('Peça'),
            if (item != null)
              ListTile(
                title: Text(TechStrings.stockItem(item)),
                subtitle: Text('Tem ${TechStrings.units(item.quantityOnHand)}'),
              )
            else
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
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
                    gap,
                    TextFormField(
                      controller: _description,
                      maxLength: 80,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(labelText: 'Descrição', counterText: ''),
                      onChanged: (_) => setState(() {}),
                      validator: (text) => (text ?? '').trim().isEmpty ? TechStrings.required : null,
                    ),
                    gap,
                    DropdownButtonFormField<DeviceCategory>(
                      initialValue: _category,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Para que equipamento'),
                      items: [
                        for (final MapEntry(key: category, value: label) in TechStrings.categories.entries)
                          DropdownMenuItem(value: category, child: Text(label)),
                      ],
                      onChanged: (category) => setState(() => _category = category!),
                    ),
                    gap,
                    TextFormField(
                      controller: _model,
                      maxLength: 120,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Marca e modelo (opcional)',
                        helperText: 'Vazio, se servir em vários',
                        counterText: '',
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                    if (known != null) ...[
                      gap,
                      Text(
                        'Junta-se a ${TechStrings.stockItem(known)}, que tem '
                        '${TechStrings.units(known.quantityOnHand)}.',
                      ),
                    ],
                  ],
                ),
              ),
            const SectionTitle('Compra'),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    controller: _quantity,
                    maxLength: 4,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(labelText: 'Quantidade', counterText: ''),
                    onChanged: (_) => setState(() {}),
                    validator: (text) => (int.tryParse(text ?? '') ?? 0) < 1 ? 'Indique 1 ou mais.' : null,
                  ),
                  gap,
                  EuroField(
                    label: 'Total pago',
                    helperText: total == null || quantity < 1
                        ? 'Por todas, com os portes'
                        : 'Por todas, com os portes: '
                              '${PtFormat.money(StockRules.unitCost(total, quantity))} cada uma',
                    onChanged: (total) => setState(() => _total = total),
                  ),
                  gap,
                  FundingField(
                    label: 'De onde saiu o dinheiro',
                    value: _funding,
                    untold: 'Já estava paga: não avisar',
                    untoldHelp: 'Conta no custo médio, sem aviso para a Finance. Serve para o que já tem em casa.',
                    onChanged: (key) => setState(() => _funding = key),
                  ),
                  gap,
                  SupplierField(
                    id: _supplierId,
                    name: _supplierName,
                    isRequired: false,
                    onChanged: (id, supplier) => setState(() {
                      _supplierId = id;
                      _supplierName = supplier?.name;
                    }),
                  ),
                  DateField(label: 'Comprada a', value: _boughtOn, onChanged: (on) => setState(() => _boughtOn = on)),
                  gap,
                  InvoiceDraftsField(_invoices),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
