import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/strings.dart';

/// "Registar agradecimento": when, and what was given (RF-TECH-89).
class RewardDialog extends StatefulWidget {
  const RewardDialog({super.key});

  @override
  State<RewardDialog> createState() => _RewardDialogState();
}

class _RewardDialogState extends State<RewardDialog> {
  final _form = GlobalKey<FormState>();
  final _note = TextEditingController();
  LisbonDate _on = today();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final last = today();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(_on.year, _on.month, _on.day),
      firstDate: DateTime(2000),
      lastDate: DateTime(last.year, last.month, last.day),
    );
    if (picked != null) setState(() => _on = LisbonDate(picked.year, picked.month, picked.day));
  }

  void _save() {
    if (_form.currentState!.validate()) Navigator.pop(context, (on: _on, note: _note.text));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Registar agradecimento'),
    scrollable: true,
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextFormField(
            controller: _note,
            autofocus: true,
            maxLength: 120,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'O que ofereceu',
              hintText: 'Desconto na próxima reparação',
              counterText: '',
            ),
            validator: (text) => (text ?? '').trim().isEmpty ? TechStrings.required : null,
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event_outlined),
            title: const Text('Data'),
            subtitle: Text(PtFormat.date(_on)),
            onTap: _pickDate,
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
