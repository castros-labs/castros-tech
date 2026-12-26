import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/strings.dart';
import '../../app/widgets/device_fields.dart';
import '../../app/widgets/device_icon.dart';
import '../../application/workorders/intake_actions.dart';

/// One of the devices of the client, or a new one on the same screen.
class DeviceStep extends StatefulWidget {
  const DeviceStep({super.key, required this.title, required this.devices, required this.onDone});

  final String title;
  final List<Doc<TechDevice>> devices;
  final ValueChanged<IntakeDevice> onDone;

  @override
  State<DeviceStep> createState() => _DeviceStepState();
}

class _DeviceStepState extends State<DeviceStep> {
  final _fields = GlobalKey<DeviceFieldsState>();
  late bool _isNew = widget.devices.isEmpty;

  @override
  Widget build(BuildContext context) {
    if (_isNew) {
      return FormScaffold(
        title: '${widget.title} · Novo equipamento',
        action: 'Continuar',
        onAction: () {
          final fields = _fields.currentState!;
          if (fields.validate()) widget.onDone(NewDevice(fields.draft));
        },
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (widget.devices.isNotEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => setState(() => _isNew = false),
                  icon: const Icon(Icons.devices),
                  label: const Text('Escolher um equipamento existente'),
                ),
              ),
            const SizedBox(height: 8),
            DeviceFields(key: _fields),
          ],
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text('${widget.title} · Equipamento')),
      body: ListView(
        children: [
          for (final device in widget.devices)
            ListTile(
              leading: Icon(deviceIcon(device.value.category)),
              title: Text(TechStrings.deviceName(device.value)),
              subtitle: Text([TechStrings.categories[device.value.category]!, ?device.value.serialOrImei].join(' · ')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => widget.onDone(ExistingDevice(device)),
            ),
          ListTile(
            leading: const Icon(Icons.add),
            title: const Text('Novo equipamento'),
            onTap: () => setState(() => _isNew = true),
          ),
        ],
      ),
    );
  }
}
