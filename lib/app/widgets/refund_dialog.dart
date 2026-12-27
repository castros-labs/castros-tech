import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:material_ui/material_ui.dart';

import '../strings.dart';
import 'date_field.dart';
import 'funding_field.dart';

typedef RefundDraft = ({Money amount, LisbonDate on, String? fundingKey});

/// "Recebido": what the supplier really gave back.
class RefundDialog extends StatefulWidget {
  const RefundDialog({
    super.key,
    required this.amount,
    required this.first,
    required this.on,
    required this.isReceived,
    required this.fundingKey,
  });

  final Money amount;

  /// No refund comes before that day.
  final LisbonDate first;

  /// The last three are what was stored, when this one is corrected.
  final LisbonDate? on;
  final bool isReceived;
  final String? fundingKey;

  @override
  State<RefundDialog> createState() => _RefundDialogState();
}

class _RefundDialogState extends State<RefundDialog> {
  final _form = GlobalKey<FormState>();
  late Money? _amount = widget.amount;
  late LisbonDate _on = widget.on ?? today();
  late String? _funding = widget.isReceived ? widget.fundingKey ?? FundingField.untoldKey : null;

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
          DateField(label: 'Recebido a', value: _on, first: widget.first, onChanged: (on) => setState(() => _on = on)),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text(CoreStrings.cancel)),
      FilledButton(onPressed: _save, child: const Text(TechStrings.save)),
    ],
  );
}
