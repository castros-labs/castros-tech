import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/routes.dart';
import '../../app/strings.dart';
import '../../app/widgets/device_icon.dart';
import '../../app/widgets/missing_page.dart';

/// New device of [clientId], or one that exists (RF-TECH-04).
class DeviceFormPage extends ConsumerWidget {
  const DeviceFormPage({super.key, this.id, this.clientId});

  final String? id;
  final String? clientId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = this.id;
    if (id == null) return _DeviceForm(initial: null, clientId: clientId!);
    return AsyncDocs(
      value: ref.watch(devicesProvider),
      builder: (context, devices) {
        final device = devices.find(id);
        if (device == null) return const MissingPage('Este equipamento já não existe.');
        return _DeviceForm(initial: device, clientId: device.value.clientId);
      },
    );
  }
}

class _DeviceForm extends ConsumerStatefulWidget {
  const _DeviceForm({required this.initial, required this.clientId});

  final Doc<TechDevice>? initial;
  final String clientId;

  @override
  ConsumerState<_DeviceForm> createState() => _DeviceFormState();
}

class _DeviceFormState extends ConsumerState<_DeviceForm> {
  final _form = GlobalKey<FormState>();

  /// What the form started from: only what was changed here is written.
  late final Doc<TechDevice>? _before = widget.initial;
  late DeviceCategory? _category = _before?.value.category;
  late final _brand = TextEditingController(text: _before?.value.brand);
  late final _model = TextEditingController(text: _before?.value.model);
  late final _serial = TextEditingController(text: _before?.value.serialOrImei);
  late final _notes = TextEditingController(text: _before?.value.notes);

  @override
  void dispose() {
    _brand.dispose();
    _model.dispose();
    _serial.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final actions = ref.read(deviceActionsProvider);
    final draft = (
      category: _category!,
      brand: _brand.text,
      model: _model.text,
      serialOrImei: _serial.text,
      notes: _notes.text,
    );
    if (_before case final before?) {
      actions.update(before, draft);
      context.pop();
    } else {
      context.pushReplacement(Routes.device(actions.create(widget.clientId, draft)));
    }
  }

  @override
  Widget build(BuildContext context) => FormScaffold(
    title: _before == null ? 'Novo equipamento' : 'Editar equipamento',
    action: TechStrings.save,
    onAction: _save,
    child: Form(
      key: _form,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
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
      ),
    ),
  );
}
