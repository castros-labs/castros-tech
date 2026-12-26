import 'dart:async';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/routes.dart';
import '../../app/strings.dart';
import '../../app/widgets/device_icon.dart';
import '../../app/widgets/feedback.dart';
import '../../app/widgets/missing_page.dart';
import '../../app/widgets/unlock_code_card.dart';
import '../../app/widgets/work_order_history.dart';
import '../../domain/refusal.dart';
import '../../domain/workorders/work_order_rules.dart';

/// A device and its unlock code (RF-TECH-04, 74…77).
class DevicePage extends ConsumerStatefulWidget {
  const DevicePage(this.id, {super.key});

  final String id;

  @override
  ConsumerState<DevicePage> createState() => _DevicePageState();
}

class _DevicePageState extends ConsumerState<DevicePage> {
  bool _deleting = false;

  Future<void> _delete(TechDevice device) async {
    // The server is asked again when deleting: another device may have created one.
    final orders = ref.read(workOrdersProvider).value?.docs ?? const <Doc<TechWorkOrder>>[];
    if (orders.any((order) => order.value.deviceId == widget.id)) {
      return showMessage(context, TechStrings.refusal(Refusal.deviceHasWorkOrders));
    }
    final confirmed = await confirm(
      context,
      title: 'Eliminar ${TechStrings.deviceName(device)}?',
      body: [
        if (device.unlockCode != null) 'O código de desbloqueio também é eliminado.',
        'Não é possível desfazer.',
      ].join(' '),
      action: TechStrings.delete,
    );
    if (!confirmed || !mounted) return;
    setState(() => _deleting = true);
    final deleted = await attempt(context, () => ref.read(deviceActionsProvider).delete(widget.id));
    if (!mounted) return;
    if (deleted) {
      showMessage(context, 'Equipamento eliminado');
      context.pop();
    } else {
      setState(() => _deleting = false);
    }
  }

  @override
  Widget build(BuildContext context) => AsyncDocs(
    value: ref.watch(devicesProvider),
    builder: (context, devices) {
      final device = devices.find(widget.id);
      if (device == null) return const MissingPage('Este equipamento já não existe.');
      final TechDevice(:category, :clientId, :serialOrImei, :notes, :unlockCode) = device.value;
      final client = ref.watch(clientsProvider).value?.find(clientId);
      final warranty = WorkOrderRules.possibleWarranty(
        ref.watch(workOrdersProvider).value?.docs ?? const <Doc<TechWorkOrder>>[],
        (order) => order.value,
        device.id,
        today(),
      );
      return Scaffold(
        appBar: AppBar(
          title: Text(TechStrings.deviceName(device.value)),
          actions: [
            if (device.pending) const PendingIcon(),
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              tooltip: TechStrings.edit,
              onPressed: () => context.push(Routes.editDevice(device.id)),
            ),
            PopupMenuButton<void>(
              enabled: !_deleting,
              itemBuilder: (context) => [
                PopupMenuItem(onTap: () => unawaited(_delete(device.value)), child: const Text('Eliminar equipamento')),
              ],
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            if (_deleting) const LinearProgressIndicator(),
            ListTile(leading: Icon(deviceIcon(category)), title: Text(TechStrings.categories[category]!)),
            if (client != null) ListTile(leading: const Icon(Icons.person_outline), title: Text(client.value.name)),
            if (serialOrImei != null)
              ListTile(
                leading: const Icon(Icons.tag),
                title: Text(serialOrImei),
                subtitle: const Text('N.º de série ou IMEI'),
              ),
            if (notes != null) ListTile(leading: const Icon(Icons.notes), title: Text(notes)),
            if (warranty != null)
              ListTile(
                leading: const Icon(Icons.verified_user_outlined),
                title: Text(TechStrings.possibleWarranty(warranty.value)),
                subtitle: Text('Até ${PtFormat.date(warranty.value.repairWarranty.until!)}'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push(Routes.workOrder(warranty.id)),
              ),
            const Divider(),
            // A new code starts hidden, whoever changed it.
            UnlockCodeCard(key: ValueKey((unlockCode?.value, unlockCode?.updatedAt)), device: device),
            WorkOrderHistory(deviceId: device.id),
          ],
        ),
      );
    },
  );
}
