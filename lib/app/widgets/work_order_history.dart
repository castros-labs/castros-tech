import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../providers.dart';
import '../routes.dart';
import '../strings.dart';
import 'section_title.dart';
import 'work_order_tiles.dart';

/// The work orders of a client, or of one device (RF-TECH-05), and a new one for them.
class WorkOrderHistory extends ConsumerWidget {
  const WorkOrderHistory({super.key, this.clientId, this.deviceId});

  final String? clientId;
  final String? deviceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orders = ref.watch(workOrdersProvider);
    final own = <Doc<TechWorkOrder>>[
      ...?orders.value?.docs.where(
        (order) => deviceId != null ? order.value.deviceId == deviceId : order.value.clientId == clientId,
      ),
    ]..sort((a, b) => b.value.receivedOn.compareTo(a.value.receivedOn));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle('Reparações: ${own.length}'),
        if (orders.hasError) const ListTile(title: Text(CoreStrings.loadFailed)),
        for (final order in own)
          WorkOrderHistoryTile(
            order,
            hasDevice: deviceId == null,
            onTap: () => context.push(Routes.workOrder(order.id)),
          ),
        ListTile(
          leading: const Icon(Icons.add),
          title: const Text(TechStrings.newWorkOrder),
          onTap: () => context.push(Routes.newWorkOrder(clientId: clientId, deviceId: deviceId)),
        ),
      ],
    );
  }
}
