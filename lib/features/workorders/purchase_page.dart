import 'dart:async';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/strings.dart';
import '../../app/widgets/date_field.dart';
import '../../app/widgets/feedback.dart';
import '../../app/widgets/form_fields_view.dart';
import '../../app/widgets/section_title.dart';
import '../../app/widgets/supplier_warranty_fields.dart';
import '../../domain/parts/part_rules.dart';

/// The purchase of one or more parts, new or to correct (RF-TECH-16, 18, 32).
class PurchasePage extends ConsumerStatefulWidget {
  const PurchasePage(this.parts, {super.key});

  /// Parts not bought yet, or the one whose purchase is corrected.
  final List<Doc<TechPart>> parts;

  @override
  ConsumerState<PurchasePage> createState() => _PurchasePageState();
}

class _PurchasePageState extends ConsumerState<PurchasePage> {
  /// Not a source: castros-finance is not told.
  static const _alreadyPaid = '';
  static const _newSupplier = '+';

  final _form = GlobalKey<FormState>();
  late final TechPart _first = widget.parts.first.value;
  late final bool _isCorrection = PartRules.isBought(_first);

  /// The parts were already here: only the purchase is missing.
  late final bool _wasHere = PartRules.isHere(_first);

  late final Set<String> _chosen = {for (final part in widget.parts) part.id};
  late final Map<String, Money?> _costs = {for (final part in widget.parts) part.id: part.value.unitCostCents};
  late String? _supplierId = _first.supplierId;
  late String? _supplierName = _first.supplierName;
  late TechSupplierWarranty? _warranty = _first.warranty;
  late LisbonDate _orderedOn = _first.orderedOn ?? _first.receivedOn ?? today();
  late LisbonDate? _receivedOn = _first.receivedOn;
  late LisbonDate? _expectedOn = _first.expectedOn;
  late Money? _shipping = _first.shippingCents;
  late String? _funding = _isCorrection ? _first.fundingKey ?? _alreadyPaid : null;
  late final _orderRef = TextEditingController(text: _first.orderRef);
  late final _tracking = TextEditingController(text: _first.trackingNumber);
  bool _isInHand = false;

  /// The fields of the warranty and of the supplier start again after another one is chosen.
  int _version = 0;
  bool _noneChosen = false;

  @override
  void dispose() {
    _orderRef.dispose();
    _tracking.dispose();
    super.dispose();
  }

  bool get _isOnTheWay => !_wasHere && !_isInHand;

  Future<void> _chooseSupplier(String? choice) async {
    if (choice == _newSupplier) {
      // The keyboard of the last field does not come back after it.
      FocusScope.of(context).unfocus();
      final created = await showDialog<({String id, TechSupplier supplier})>(
        context: context,
        builder: (context) => const _NewSupplierDialog(),
      );
      if (!mounted) return;
      setState(() {
        _version++;
        if (created != null) _setSupplier(created.id, created.supplier);
      });
      return;
    }
    setState(() {
      _version++;
      _setSupplier(choice, ref.read(suppliersProvider).value?.find(choice)?.value);
    });
  }

  void _setSupplier(String? id, TechSupplier? supplier) {
    _supplierId = id;
    _supplierName = supplier?.name;
    _warranty = supplier?.warranty;
  }

  void _save() {
    final isValid = _form.currentState!.validate();
    setState(() => _noneChosen = _chosen.isEmpty);
    if (!isValid || _noneChosen) return;
    Navigator.pop<PurchaseDraft>(context, (
      supplierId: _supplierId,
      supplierName: _supplierName,
      warranty: _warranty,
      orderedOn: _orderedOn,
      receivedOn: _wasHere
          ? _receivedOn
          : _isInHand
          ? _orderedOn
          : null,
      expectedOn: _isOnTheWay ? _expectedOn : _first.expectedOn,
      orderRef: _orderRef.text,
      tracking: _tracking.text,
      fundingKey: _funding == _alreadyPaid ? null : _funding,
      shipping: _shipping ?? Money.zero,
      unitCosts: {
        for (final part in widget.parts)
          if (_chosen.contains(part.id)) part.id: _costs[part.id]!,
      },
    ));
  }

  @override
  Widget build(BuildContext context) {
    final suppliers = ref.watch(suppliersProvider).value?.docs ?? const [];
    // Loaded by the time the purchase is saved: it learns the real cost.
    ref.watch(priceBookProvider);
    final sources = ref.watch(fundingProvider).sources;
    final (supplierId, funding) = (_supplierId, _funding);
    final error = Theme.of(context).colorScheme.error;
    const gap = SizedBox(height: 12);
    return FormScaffold(
      title: _isCorrection
          ? 'Corrigir compra'
          : _wasHere
          ? 'Registar compra'
          : widget.parts.length == 1
          ? 'Encomendar peça'
          : 'Encomendar peças',
      action: TechStrings.save,
      onAction: _save,
      child: Form(
        key: _form,
        child: FormFieldsView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            SectionTitle(widget.parts.length == 1 ? 'Peça' : 'Peças'),
            for (final part in widget.parts) ...[
              if (widget.parts.length == 1)
                ListTile(title: Text(TechStrings.partName(part.value)), subtitle: Text(part.value.model))
              else
                CheckboxListTile(
                  title: Text(TechStrings.partName(part.value)),
                  subtitle: Text(part.value.model),
                  value: _chosen.contains(part.id),
                  onChanged: (isChosen) => setState(() => isChosen! ? _chosen.add(part.id) : _chosen.remove(part.id)),
                ),
              if (_chosen.contains(part.id))
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: EuroField(
                    label: part.value.quantity == 1 ? 'Quanto custou' : 'Quanto custou cada uma',
                    helperText: 'Sem os portes',
                    initialValue: _costs[part.id],
                    onChanged: (cost) => _costs[part.id] = cost,
                  ),
                ),
            ],
            if (_noneChosen)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text('Escolha pelo menos uma peça.', style: TextStyle(color: error)),
              ),
            const SectionTitle('Compra'),
            if (!_wasHere && !_isCorrection)
              SwitchListTile(
                title: const Text('Já a tenho comigo'),
                subtitle: const Text('Comprada ao balcão, sem esperar'),
                value: _isInHand,
                onChanged: (isInHand) => setState(() => _isInHand = isInHand),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<String?>(
                    key: ValueKey(('supplier', _version)),
                    initialValue: supplierId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Fornecedor'),
                    items: [
                      for (final supplier in suppliers)
                        if (supplier.value.active || supplier.id == supplierId)
                          DropdownMenuItem(
                            value: supplier.id,
                            child: Text(supplier.value.name, overflow: TextOverflow.ellipsis),
                          ),
                      // Not on this phone yet.
                      if (supplierId != null && !suppliers.any((supplier) => supplier.id == supplierId))
                        DropdownMenuItem(
                          value: supplierId,
                          child: Text(_supplierName ?? '', overflow: TextOverflow.ellipsis),
                        ),
                      const DropdownMenuItem(value: _newSupplier, child: Text('Novo fornecedor…')),
                    ],
                    onChanged: (choice) => unawaited(_chooseSupplier(choice)),
                    validator: (id) => id == null ? 'Escolha o fornecedor.' : null,
                  ),
                  gap,
                  SupplierWarrantyFields(
                    key: ValueKey(('warranty', _version)),
                    initial: _warranty,
                    onChanged: (warranty) => _warranty = warranty,
                  ),
                  gap,
                  DropdownButtonFormField<String>(
                    initialValue: funding,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: 'De onde saiu o dinheiro',
                      helperMaxLines: 3,
                      helperText: funding == _alreadyPaid
                          ? 'Conta no custo da reparação, sem aviso para a Finance'
                          : 'A Finance recebe um aviso para confirmar',
                    ),
                    items: [
                      for (final source in sources)
                        DropdownMenuItem(
                          value: source.key,
                          child: Text(source.label, overflow: TextOverflow.ellipsis),
                        ),
                      if (funding != null && funding != _alreadyPaid && !sources.any((source) => source.key == funding))
                        DropdownMenuItem(value: funding, child: Text(funding)),
                      const DropdownMenuItem(
                        value: _alreadyPaid,
                        child: Text('Já estava paga: não avisar', overflow: TextOverflow.ellipsis),
                      ),
                    ],
                    onChanged: (key) => setState(() => _funding = key),
                    validator: (key) => key == null ? 'Escolha a origem do dinheiro.' : null,
                  ),
                  gap,
                  EuroField(
                    label: 'Portes pagos (opcional)',
                    initialValue: _shipping,
                    isRequired: false,
                    onChanged: (shipping) => _shipping = shipping,
                  ),
                  DateField(
                    label: 'Comprada a',
                    value: _orderedOn,
                    last: _wasHere ? _receivedOn : null,
                    onChanged: (on) => setState(() => _orderedOn = on),
                  ),
                  if (_wasHere)
                    DateField(
                      label: 'Chegou a',
                      value: _receivedOn!,
                      first: _orderedOn,
                      onChanged: (on) => setState(() => _receivedOn = on),
                    ),
                  if (_isOnTheWay)
                    OptionalDateField(
                      label: 'Data prevista',
                      value: _expectedOn,
                      first: _orderedOn,
                      onChanged: (on) => setState(() => _expectedOn = on),
                    ),
                  gap,
                  TextFormField(
                    controller: _orderRef,
                    maxLength: 80,
                    decoration: const InputDecoration(labelText: 'Número da encomenda (opcional)', counterText: ''),
                  ),
                  if (!_isInHand) ...[
                    gap,
                    TextFormField(
                      controller: _tracking,
                      maxLength: 300,
                      decoration: const InputDecoration(
                        labelText: 'Tracking (opcional)',
                        helperText: 'O número, ou o link para o seguir',
                        counterText: '',
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Only what a purchase needs. The rest is filled in later, in "Fornecedores".
class _NewSupplierDialog extends ConsumerStatefulWidget {
  const _NewSupplierDialog();

  @override
  ConsumerState<_NewSupplierDialog> createState() => _NewSupplierDialogState();
}

class _NewSupplierDialogState extends ConsumerState<_NewSupplierDialog> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  TechSupplierWarranty? _warranty;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    ({String id, TechSupplier supplier})? created;
    final saved = await attempt(context, () async {
      created = ref.read(supplierActionsProvider).create((
        name: _name.text,
        website: '',
        contact: '',
        warranty: _warranty,
        refundCap: null,
        carrier: '',
        notes: '',
      ), ref.read(suppliersProvider).value?.docs ?? const []);
    });
    if (saved && mounted) Navigator.pop(context, created);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Novo fornecedor'),
    scrollable: true,
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: _name,
            autofocus: true,
            maxLength: 80,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Nome', counterText: ''),
            validator: (text) => (text ?? '').trim().isEmpty ? TechStrings.required : null,
          ),
          const SizedBox(height: 12),
          SupplierWarrantyFields(initial: null, onChanged: (warranty) => _warranty = warranty),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text(CoreStrings.cancel)),
      FilledButton(onPressed: () => unawaited(_save()), child: const Text(TechStrings.save)),
    ],
  );
}
