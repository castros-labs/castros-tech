import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/routes.dart';
import '../../app/strings.dart';
import '../../app/widgets/device_fields.dart';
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
  final _fields = GlobalKey<DeviceFieldsState>();

  /// What the form started from: only what was changed here is written.
  late final Doc<TechDevice>? _before = widget.initial;

  void _save() {
    final fields = _fields.currentState!;
    if (!fields.validate()) return;
    final actions = ref.read(deviceActionsProvider);
    if (_before case final before?) {
      actions.update(before, fields.draft);
      context.pop();
    } else {
      context.pushReplacement(Routes.device(actions.create(widget.clientId, fields.draft)));
    }
  }

  @override
  Widget build(BuildContext context) => FormScaffold(
    title: _before == null ? 'Novo equipamento' : 'Editar equipamento',
    action: TechStrings.save,
    onAction: _save,
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: DeviceFields(key: _fields, initial: _before?.value),
    ),
  );
}
