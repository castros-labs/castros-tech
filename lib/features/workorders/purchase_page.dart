import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/strings.dart';
import '../../app/widgets/date_field.dart';
import '../../app/widgets/form_fields_view.dart';
import '../../app/widgets/funding_field.dart';
import '../../app/widgets/invoices.dart';
import '../../app/widgets/section_title.dart';
import '../../app/widgets/supplier_field.dart';
import '../../app/widgets/supplier_warranty_fields.dart';
import '../../application/files/invoices.dart';
import '../../domain/parts/part_rules.dart';

/// The purchase as it was filled in, with its invoices.
typedef PurchaseAnswer = ({PurchaseDraft purchase, List<InvoiceDraft> invoices});

/// The purchase of one or more parts, new or to correct (RF-TECH-16, 18, 19, 32).
class PurchasePage extends ConsumerStatefulWidget {
  const PurchasePage(this.parts, {super.key});

  /// Parts not bought yet, or the one whose purchase is corrected.
  final List<Doc<TechPart>> parts;

  @override
  ConsumerState<PurchasePage> createState() => _PurchasePageState();
}

class _PurchasePageState extends ConsumerState<PurchasePage> {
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
  late String? _funding = _isCorrection ? _first.fundingKey ?? FundingField.untoldKey : null;
  late final _orderRef = TextEditingController(text: _first.orderRef);
  late final _tracking = TextEditingController(text: _first.trackingNumber);
  late final InvoiceDrafts _invoices;
  bool _isInHand = false;

  /// The fields of the warranty start again after another supplier is chosen.
  int _version = 0;
  bool _noneChosen = false;

  @override
  void initState() {
    super.initState();
    _invoices = InvoiceDrafts(ref.read(invoicesProvider));
  }

  @override
  void dispose() {
    _invoices.dispose();
    _orderRef.dispose();
    _tracking.dispose();
    super.dispose();
  }

  bool get _isOnTheWay => !_wasHere && !_isInHand;

  void _chooseSupplier(String? id, TechSupplier? supplier) => setState(() {
    _version++;
    _supplierId = id;
    _supplierName = supplier?.name;
    _warranty = supplier?.warranty;
  });

  void _save() {
    final isValid = _form.currentState!.validate();
    setState(() => _noneChosen = _chosen.isEmpty);
    if (!isValid || _noneChosen || _invoices.isWorking) return;
    final purchase = (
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
      fundingKey: _funding == FundingField.untoldKey ? null : _funding,
      shipping: _shipping ?? Money.zero,
      unitCosts: {
        for (final part in widget.parts)
          if (_chosen.contains(part.id)) part.id: _costs[part.id]!,
      },
    );
    Navigator.pop<PurchaseAnswer>(context, (purchase: purchase, invoices: _invoices.take()));
  }

  @override
  Widget build(BuildContext context) {
    // Loaded by the time the purchase is saved: it learns the real cost.
    ref.watch(priceBookProvider);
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
                  SupplierField(id: _supplierId, name: _supplierName, onChanged: _chooseSupplier),
                  gap,
                  SupplierWarrantyFields(
                    key: ValueKey(('warranty', _version)),
                    initial: _warranty,
                    onChanged: (warranty) => _warranty = warranty,
                  ),
                  gap,
                  FundingField(
                    label: 'De onde saiu o dinheiro',
                    value: _funding,
                    untold: 'Já estava paga: não avisar',
                    untoldHelp: 'Conta no custo da reparação, sem aviso para a Finance',
                    onChanged: (key) => setState(() => _funding = key),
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
                  if (!_isCorrection) ...[gap, InvoiceDraftsField(_invoices)],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
