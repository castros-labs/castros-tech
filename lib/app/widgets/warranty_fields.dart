import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// The warranty of the repair (RF-TECH-14), inside a [Form].
class WarrantyFields extends StatelessWidget {
  const WarrantyFields({super.key, required this.isOn, required this.onChanged, required this.days});

  final bool isOn;
  final ValueChanged<bool> onChanged;
  final TextEditingController days;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Garantia da reparação'),
        value: isOn,
        onChanged: onChanged,
      ),
      if (isOn)
        TextFormField(
          controller: days,
          maxLength: 4,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(labelText: 'Dias de garantia', counterText: ''),
          validator: (text) {
            final value = int.tryParse(text ?? '');
            return value == null || value < 1 || value > 3650 ? 'Indique entre 1 e 3650 dias.' : null;
          },
        ),
    ],
  );
}
