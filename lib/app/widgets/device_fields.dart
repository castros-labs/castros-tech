import 'package:castros_contracts/castros_contracts.dart';
import 'package:material_ui/material_ui.dart';

import '../../application/devices/device_actions.dart';
import '../strings.dart';
import 'device_icon.dart';

/// The form of a device (RF-TECH-04).
class DeviceFields extends StatefulWidget {
  const DeviceFields({super.key, this.initial});

  final TechDevice? initial;

  @override
  State<DeviceFields> createState() => DeviceFieldsState();
}

class DeviceFieldsState extends State<DeviceFields> {
  final _form = GlobalKey<FormState>();
  late DeviceCategory? _category = widget.initial?.category;
  late final _brand = TextEditingController(text: widget.initial?.brand);
  late final _model = TextEditingController(text: widget.initial?.model);
  late final _serial = TextEditingController(text: widget.initial?.serialOrImei);
  late final _notes = TextEditingController(text: widget.initial?.notes);

  bool validate() => _form.currentState!.validate();

  /// Only once the form is valid.
  DeviceDraft get draft =>
      (category: _category!, brand: _brand.text, model: _model.text, serialOrImei: _serial.text, notes: _notes.text);

  @override
  void dispose() {
    _brand.dispose();
    _model.dispose();
    _serial.dispose();
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<DeviceCategory>(
          initialValue: _category,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Categoria'),
          items: [
            for (final MapEntry(key: category, value: label) in TechStrings.categories.entries)
              DropdownMenuItem(
                value: category,
                child: Row(children: [Icon(deviceIcon(category)), const SizedBox(width: 12), Text(label)]),
              ),
          ],
          onChanged: (category) => _category = category,
          validator: (category) => category == null ? 'Escolha a categoria.' : null,
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _brand,
          maxLength: 40,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(labelText: 'Marca', counterText: ''),
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _model,
          maxLength: 60,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(labelText: 'Modelo', counterText: ''),
          validator: (model) =>
              (model ?? '').trim().isEmpty && _brand.text.trim().isEmpty ? 'Indique a marca ou o modelo.' : null,
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _serial,
          maxLength: 40,
          autocorrect: false,
          textCapitalization: TextCapitalization.characters,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(labelText: 'N.º de série ou IMEI (opcional)', counterText: ''),
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _notes,
          maxLength: 1000,
          minLines: 2,
          maxLines: 6,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Notas (opcional)',
            helperText: TechStrings.noPersonalData,
            helperMaxLines: 2,
            counterText: '',
          ),
        ),
      ],
    ),
  );
}
