import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/strings.dart';
import '../../app/widgets/date_field.dart';
import '../../app/widgets/funding_field.dart';
import '../../app/widgets/supplier_warranty_fields.dart';
import '../../application/claims/claim_actions.dart';

typedef ResultDraft = ({TechClaimStatus status, LisbonDate on, Money? refund});
typedef ReplacementDraft = ({bool toStock, LisbonDate on, TechSupplierWarranty? warranty});

const _gap = SizedBox(height: 12);

/// Fields and "Guardar". [onSave] only runs when they are valid.
class _FormDialog extends StatefulWidget {
  const _FormDialog({required this.title, required this.onSave, required this.children});

  final String title;
  final VoidCallback onSave;
  final List<Widget> children;

  @override
  State<_FormDialog> createState() => _FormDialogState();
}

class _FormDialogState extends State<_FormDialog> {
  final _form = GlobalKey<FormState>();

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    scrollable: true,
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: widget.children,
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text(CoreStrings.cancel)),
      FilledButton(
        onPressed: () {
          if (_form.currentState!.validate()) widget.onSave();
        },
        child: const Text(TechStrings.save),
      ),
    ],
  );
}

/// The fault, as the supplier will read it.
class DescriptionField extends StatelessWidget {
  const DescriptionField(this.controller, {super.key, this.autofocus = false});

  final TextEditingController controller;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: controller,
    autofocus: autofocus,
    maxLength: 500,
    minLines: 3,
    maxLines: 8,
    textCapitalization: TextCapitalization.sentences,
    decoration: const InputDecoration(labelText: 'O que tem a peça', alignLabelWithHint: true),
    validator: (text) => (text ?? '').trim().isEmpty ? 'Descreva a anomalia.' : null,
  );
}

class DescriptionDialog extends StatefulWidget {
  const DescriptionDialog(this.text, {super.key});

  final String text;

  @override
  State<DescriptionDialog> createState() => _DescriptionDialogState();
}

class _DescriptionDialogState extends State<DescriptionDialog> {
  late final _text = TextEditingController(text: widget.text);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _FormDialog(
    title: 'Corrigir descrição',
    onSave: () => Navigator.pop(context, _text.text),
    children: [DescriptionField(_text, autofocus: true)],
  );
}

/// Only a day.
class DayDialog extends StatefulWidget {
  const DayDialog({super.key, required this.title, required this.label, required this.first});

  final String title;
  final String label;
  final LisbonDate first;

  @override
  State<DayDialog> createState() => _DayDialogState();
}

class _DayDialogState extends State<DayDialog> {
  LisbonDate _on = today();

  @override
  Widget build(BuildContext context) => _FormDialog(
    title: widget.title,
    onSave: () => Navigator.pop(context, _on),
    children: [
      DateField(label: widget.label, value: _on, first: widget.first, onChanged: (on) => setState(() => _on = on)),
    ],
  );
}

class RmaDialog extends StatefulWidget {
  const RmaDialog(this.claim, {super.key});

  final TechClaim claim;

  @override
  State<RmaDialog> createState() => _RmaDialogState();
}

class _RmaDialogState extends State<RmaDialog> {
  late final _number = TextEditingController(text: widget.claim.rmaNumber);
  late final _instructions = TextEditingController(text: widget.claim.instructions);
  late LisbonDate? _on = widget.claim.rmaOpenedOn ?? (widget.claim.rmaNumber == null ? today() : null);

  @override
  void dispose() {
    _number.dispose();
    _instructions.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _FormDialog(
    title: 'RMA do fornecedor',
    onSave: () => Navigator.pop<RmaDraft>(context, (
      number: _number.text,
      openedOn: _number.text.trim().isEmpty && _instructions.text.trim().isEmpty ? null : _on,
      instructions: _instructions.text,
    )),
    children: [
      TextFormField(
        controller: _number,
        autofocus: true,
        maxLength: 80,
        decoration: const InputDecoration(labelText: 'Número de RMA (opcional)', counterText: ''),
      ),
      OptionalDateField(
        label: 'Aberto a',
        value: _on,
        first: widget.claim.openedOn,
        last: today(),
        onChanged: (on) => setState(() => _on = on),
      ),
      TextFormField(
        controller: _instructions,
        maxLength: 500,
        minLines: 2,
        maxLines: 6,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(
          labelText: 'Instruções do fornecedor (opcional)',
          alignLabelWithHint: true,
          counterText: '',
        ),
      ),
    ],
  );
}

class ShipmentDialog extends StatefulWidget {
  const ShipmentDialog(this.claim, {super.key, required this.carrier});

  final TechClaim claim;

  /// The one that is used with this supplier.
  final String? carrier;

  @override
  State<ShipmentDialog> createState() => _ShipmentDialogState();
}

class _ShipmentDialogState extends State<ShipmentDialog> {
  late final TechClaimShipment? _before = widget.claim.shipment;
  late final _carrier = TextEditingController(text: _before == null ? widget.carrier : _before.carrier);
  late final _tracking = TextEditingController(text: _before?.trackingNumber);
  late LisbonDate _on = _before?.shippedOn ?? today();
  Money? _shipping;
  String? _funding;

  @override
  void initState() {
    super.initState();
    if (_before case TechClaimShipment(:final shippingCents, :final fundingKey) when shippingCents.isPositive) {
      _shipping = shippingCents;
      _funding = fundingKey ?? FundingField.untoldKey;
    }
  }

  @override
  void dispose() {
    _carrier.dispose();
    _tracking.dispose();
    super.dispose();
  }

  void _save() {
    final isPaid = _shipping?.isPositive ?? false;
    Navigator.pop(
      context,
      TechClaimShipment(
        shippedOn: _on,
        carrier: _text(_carrier),
        trackingNumber: _text(_tracking),
        shippingCents: _shipping ?? Money.zero,
        fundingKey: isPaid ? FundingField.stored(_funding) : null,
      ),
    );
  }

  static String? _text(TextEditingController field) => field.text.trim().isEmpty ? null : field.text.trim();

  @override
  Widget build(BuildContext context) => _FormDialog(
    title: _before == null ? 'Peça enviada' : 'Corrigir envio',
    onSave: _save,
    children: [
      DateField(
        label: 'Enviada a',
        value: _on,
        first: widget.claim.exceptionDecidedOn ?? widget.claim.openedOn,
        last: widget.claim.resolvedOn,
        onChanged: (on) => setState(() => _on = on),
      ),
      TextFormField(
        controller: _carrier,
        maxLength: 80,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(labelText: 'Transportadora (opcional)', counterText: ''),
      ),
      _gap,
      TextFormField(
        controller: _tracking,
        maxLength: 300,
        decoration: const InputDecoration(labelText: 'Tracking: número ou link (opcional)', counterText: ''),
      ),
      _gap,
      EuroField(
        label: 'Portes que pagou (opcional)',
        initialValue: _shipping,
        isRequired: false,
        onChanged: (shipping) => setState(() => _shipping = shipping),
      ),
      if (_shipping?.isPositive ?? false) ...[
        _gap,
        FundingField(
          label: 'De onde saíram os portes',
          value: _funding,
          untold: 'Já estavam pagos: não avisar',
          untoldHelp: 'Contam no lucro, sem aviso para a Finance',
          onChanged: (key) => setState(() => _funding = key),
        ),
      ],
    ],
  );
}

class ResultDialog extends StatefulWidget {
  const ResultDialog(this.claim, {super.key, required this.cost});

  final TechClaim claim;

  /// What the part cost, when this phone knows it.
  final Money? cost;

  @override
  State<ResultDialog> createState() => _ResultDialogState();
}

class _ResultDialogState extends State<ResultDialog> {
  static const _results = {
    TechClaimStatus.confirmedReplacement: ('Manda outra peça', 'Avaria confirmada'),
    TechClaimStatus.confirmedRefund: ('Devolve o dinheiro', 'Avaria confirmada'),
    TechClaimStatus.rejected: ('Avaria não confirmada', 'Os portes ficam por sua conta'),
  };

  TechClaimStatus _status = TechClaimStatus.confirmedReplacement;
  LisbonDate _on = today();
  late Money? _refund = (widget.cost?.isPositive ?? false) ? widget.cost : null;

  @override
  Widget build(BuildContext context) => _FormDialog(
    title: 'Resposta do fornecedor',
    onSave: () => Navigator.pop<ResultDraft>(context, (
      status: _status,
      on: _on,
      refund: _status == TechClaimStatus.confirmedRefund ? _refund : null,
    )),
    children: [
      RadioGroup<TechClaimStatus>(
        groupValue: _status,
        onChanged: (status) => setState(() => _status = status!),
        child: Column(
          children: [
            for (final MapEntry(key: status, value: (title, subtitle)) in _results.entries)
              RadioListTile(
                contentPadding: EdgeInsets.zero,
                value: status,
                title: Text(title),
                subtitle: Text(subtitle),
              ),
          ],
        ),
      ),
      if (_status == TechClaimStatus.confirmedRefund) ...[
        _gap,
        EuroField(
          label: 'Reembolso previsto',
          helperText: 'Só conta quando o receber.',
          initialValue: _refund,
          onChanged: (refund) => _refund = refund,
          validator: (amount) => amount.isPositive ? null : 'Escreva quanto vai receber.',
        ),
      ],
      DateField(
        label: 'Resposta a',
        value: _on,
        first: widget.claim.shipment?.shippedOn ?? widget.claim.exceptionDecidedOn ?? widget.claim.openedOn,
        onChanged: (on) => setState(() => _on = on),
      ),
    ],
  );
}

class ShippingRefundDialog extends StatefulWidget {
  const ShippingRefundDialog({super.key, required this.paid, required this.proposed, required this.cap});

  final Money paid;
  final Money proposed;
  final Money? cap;

  @override
  State<ShippingRefundDialog> createState() => _ShippingRefundDialogState();
}

class _ShippingRefundDialogState extends State<ShippingRefundDialog> {
  late Money? _amount = widget.proposed;

  @override
  Widget build(BuildContext context) => _FormDialog(
    title: 'Reembolso dos portes',
    onSave: () => Navigator.pop(context, _amount),
    children: [
      EuroField(
        label: 'Quanto vai receber',
        helperText: [
          'Pagou ${PtFormat.money(widget.paid)}.',
          if (widget.cap case final cap?) 'Este fornecedor reembolsa até ${PtFormat.money(cap)}.',
        ].join(' '),
        initialValue: _amount,
        autofocus: true,
        onChanged: (amount) => _amount = amount,
        validator: (amount) => amount.isPositive ? null : 'Se não vai receber nada, escolha "Não".',
      ),
    ],
  );
}

/// The replacement arrived. It costs nothing in either place.
class ReplacementDialog extends StatefulWidget {
  const ReplacementDialog({
    super.key,
    required this.first,
    required this.warranty,
    required this.canUse,
    required this.isDelivered,
  });

  final LisbonDate first;

  /// What the supplier usually gives.
  final TechSupplierWarranty? warranty;

  /// Not with a cancelled work order.
  final bool canUse;
  final bool isDelivered;

  @override
  State<ReplacementDialog> createState() => _ReplacementDialogState();
}

class _ReplacementDialogState extends State<ReplacementDialog> {
  late bool _toStock = !widget.canUse || widget.isDelivered;
  late TechSupplierWarranty? _warranty = widget.warranty;
  LisbonDate _on = today();

  @override
  Widget build(BuildContext context) => _FormDialog(
    title: 'Peça de substituição',
    onSave: () =>
        Navigator.pop<ReplacementDraft>(context, (toStock: _toStock, on: _on, warranty: _toStock ? null : _warranty)),
    children: [
      if (widget.canUse)
        RadioGroup<bool>(
          groupValue: _toStock,
          onChanged: (toStock) => setState(() => _toStock = toStock!),
          child: Column(
            children: [
              RadioListTile(
                contentPadding: EdgeInsets.zero,
                value: false,
                title: const Text('Usar nesta reparação'),
                subtitle: widget.isDelivered ? const Text('O equipamento já foi entregue') : null,
              ),
              const RadioListTile(contentPadding: EdgeInsets.zero, value: true, title: Text('Guardar no stock')),
            ],
          ),
        )
      else
        const Text('A reparação foi cancelada: a peça vai para o stock.'),
      DateField(label: 'Chegou a', value: _on, first: widget.first, onChanged: (on) => setState(() => _on = on)),
      if (_toStock)
        const Text('Entra sem custo. O stock não guarda a garantia de cada peça.')
      else ...[
        const Text('Entra sem custo, com uma garantia nova do fornecedor.'),
        _gap,
        SupplierWarrantyFields(initial: _warranty, onChanged: (warranty) => _warranty = warranty),
      ],
    ],
  );
}
