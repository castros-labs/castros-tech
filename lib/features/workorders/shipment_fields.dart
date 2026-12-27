import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/strings.dart';
import '../../app/widgets/date_field.dart';
import '../../app/widgets/form_fields_view.dart';
import '../../app/widgets/funding_field.dart';
import '../../domain/parts/closure_rules.dart';

/// A shipment back to a supplier while it is being typed.
class ShipmentInput {
  ShipmentInput({this.supplierId, this.supplierName});

  ShipmentInput.of(TechReturnShipment shipment)
    : supplierId = shipment.supplierId,
      supplierName = shipment.supplierName,
      sentOn = shipment.sentOn,
      tracking = shipment.trackingNumber ?? '',
      shipping = shipment.shippingCents,
      funding = shipment.shippingFundingKey ?? FundingField.untoldKey,
      refund = shipment.refundCents;

  final String? supplierId;
  final String? supplierName;
  LisbonDate sentOn = today();
  String tracking = '';
  Money? shipping;
  String? funding;

  /// Null: what its parts cost.
  Money? refund;

  ReturnDraft draft(List<String> partIds, {required Money cost}) => (
    supplierId: supplierId,
    supplierName: supplierName,
    partIds: partIds,
    sentOn: sentOn,
    tracking: tracking,
    shipping: shipping ?? Money.zero,
    fundingKey: FundingField.stored(funding),
    refund: refund ?? cost,
  );
}

/// What is asked about a shipment. [cost] is the one of its parts.
class ShipmentFields extends StatelessWidget {
  const ShipmentFields(
    this.input, {
    super.key,
    required this.cost,
    required this.onChanged,
    this.isRefundOpen = true,
    this.first,
  });

  final ShipmentInput input;
  final Money cost;
  final VoidCallback onChanged;

  /// Not received nor refused yet.
  final bool isRefundOpen;

  /// The parts were bought on that day.
  final LisbonDate? first;

  void _set(VoidCallback change) {
    change();
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12);
    final hasShipping = input.shipping?.isPositive ?? false;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        EuroField(
          label: 'Portes da devolução (opcional)',
          initialValue: input.shipping,
          isRequired: false,
          onChanged: (shipping) => _set(() => input.shipping = shipping),
        ),
        if (hasShipping) ...[
          gap,
          FundingField(
            label: 'De onde saíram os portes',
            value: input.funding,
            untold: 'Já estavam pagos: não avisar',
            untoldHelp: 'Contam no prejuízo, sem aviso para a Finance',
            onChanged: (key) => _set(() => input.funding = key),
          ),
        ],
        if (isRefundOpen) ...[
          gap,
          EuroField(
            // Follows the parts until another amount is typed.
            key: ValueKey(input.refund == null ? cost : null),
            label: 'Reembolso previsto',
            helperText: 'Conta já. A Finance só é avisada quando o receber.',
            initialValue: input.refund ?? cost,
            onChanged: (refund) => _set(() => input.refund = refund),
          ),
        ],
        DateField(
          label: 'Enviada a',
          value: input.sentOn,
          first: first,
          onChanged: (on) => _set(() => input.sentOn = on),
        ),
        gap,
        TextFormField(
          initialValue: input.tracking,
          maxLength: 300,
          decoration: const InputDecoration(labelText: 'Tracking (opcional)', counterText: ''),
          onChanged: (tracking) => input.tracking = tracking,
        ),
      ],
    );
  }
}

/// "Corrigir devolução".
class ShipmentPage extends StatefulWidget {
  const ShipmentPage(this.shipment, {super.key});

  final TechReturnShipment shipment;

  @override
  State<ShipmentPage> createState() => _ShipmentPageState();
}

class _ShipmentPageState extends State<ShipmentPage> {
  final _form = GlobalKey<FormState>();
  late final _input = ShipmentInput.of(widget.shipment);

  @override
  Widget build(BuildContext context) => FormScaffold(
    title: 'Corrigir devolução',
    action: TechStrings.save,
    onAction: () {
      if (!_form.currentState!.validate()) return;
      Navigator.pop<ReturnDraft>(context, _input.draft(widget.shipment.partIds, cost: widget.shipment.refundCents));
    },
    child: Form(
      key: _form,
      child: FormFieldsView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          ShipmentFields(
            _input,
            cost: widget.shipment.refundCents,
            isRefundOpen: widget.shipment.refund == TechRefundState.expected,
            onChanged: () => setState(() {}),
          ),
        ],
      ),
    ),
  );
}

typedef RefundDraft = ({Money amount, LisbonDate on, String? fundingKey});

/// "Recebido": what the supplier really gave back.
class RefundDialog extends StatefulWidget {
  const RefundDialog(this.shipment, {super.key});

  final TechReturnShipment shipment;

  @override
  State<RefundDialog> createState() => _RefundDialogState();
}

class _RefundDialogState extends State<RefundDialog> {
  final _form = GlobalKey<FormState>();
  late Money? _amount = widget.shipment.refundCents;
  late LisbonDate _on = widget.shipment.refundedOn ?? today();
  late String? _funding = widget.shipment.refund == TechRefundState.received
      ? widget.shipment.refundFundingKey ?? FundingField.untoldKey
      : null;

  void _save() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop<RefundDraft>(context, (amount: _amount!, on: _on, fundingKey: FundingField.stored(_funding)));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Reembolso recebido'),
    scrollable: true,
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          EuroField(
            label: 'Quanto recebeu',
            initialValue: _amount,
            onChanged: (amount) => _amount = amount,
            validator: (amount) => amount.isPositive ? null : 'Se não recebeu nada, escolha "Não vai haver reembolso".',
          ),
          const SizedBox(height: 12),
          FundingField(
            label: 'Para onde foi o dinheiro',
            value: _funding,
            untold: 'Não avisar a Finance',
            untoldHelp: 'Conta na reparação, sem aviso para a Finance',
            onChanged: (key) => setState(() => _funding = key),
          ),
          DateField(
            label: 'Recebido a',
            value: _on,
            first: widget.shipment.sentOn,
            onChanged: (on) => setState(() => _on = on),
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
