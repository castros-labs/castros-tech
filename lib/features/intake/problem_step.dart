import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/strings.dart';
import '../../app/widgets/date_field.dart';
import '../../app/widgets/warranty_fields.dart';
import '../../domain/workorders/work_order_rules.dart';

typedef ProblemAnswer = ({String problem, String damage, LisbonDate receivedOn, bool hasWarranty, int warrantyDays});

/// What the client says, the damage in sight, the day and the warranty of the repair.
class ProblemStep extends StatefulWidget {
  const ProblemStep({super.key, required this.title, required this.onDone});

  final String title;
  final ValueChanged<ProblemAnswer> onDone;

  @override
  State<ProblemStep> createState() => _ProblemStepState();
}

class _ProblemStepState extends State<ProblemStep> {
  final _form = GlobalKey<FormState>();
  final _problem = TextEditingController();
  final _damage = TextEditingController();
  final _days = TextEditingController(text: '${WorkOrderRules.defaultWarrantyDays}');
  LisbonDate _receivedOn = today();
  bool _hasWarranty = true;

  @override
  void dispose() {
    _problem.dispose();
    _damage.dispose();
    _days.dispose();
    super.dispose();
  }

  void _create() {
    if (!_form.currentState!.validate()) return;
    widget.onDone((
      problem: _problem.text,
      damage: _damage.text,
      receivedOn: _receivedOn,
      hasWarranty: _hasWarranty,
      warrantyDays: _hasWarranty ? int.parse(_days.text) : WorkOrderRules.defaultWarrantyDays,
    ));
  }

  @override
  Widget build(BuildContext context) => FormScaffold(
    title: '${widget.title} · Problema',
    action: 'Criar WO',
    onAction: _create,
    child: Form(
      key: _form,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: _problem,
              maxLength: 1000,
              minLines: 2,
              maxLines: 6,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Problema',
                helperText: TechStrings.noPersonalData,
                helperMaxLines: 2,
                counterText: '',
              ),
              validator: (text) => (text ?? '').trim().isEmpty ? TechStrings.required : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _damage,
              maxLength: 1000,
              minLines: 2,
              maxLines: 6,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Danos visíveis (opcional)', counterText: ''),
            ),
            DateField(
              label: 'Data de receção',
              value: _receivedOn,
              onChanged: (on) => setState(() => _receivedOn = on),
            ),
            WarrantyFields(isOn: _hasWarranty, onChanged: (isOn) => setState(() => _hasWarranty = isOn), days: _days),
          ],
        ),
      ),
    ),
  );
}
