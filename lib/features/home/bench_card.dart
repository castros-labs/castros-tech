import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../app/strings.dart';
import '../../domain/workorders/work_order_rules.dart';

/// Work orders in each state, with how long the oldest one has been there.
class BenchCard extends ConsumerWidget {
  const BenchCard(this.orders, {super.key});

  final DocList<TechWorkOrder> orders;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(todayProvider);
    final ThemeData(:colorScheme, :textTheme) = Theme.of(context);
    final ages = <WoStatus, List<int>>{};
    for (final Doc(:value) in orders.docs) {
      ages.putIfAbsent(value.status, () => []).add(WorkOrderRules.daysInState(value, today));
    }
    final rows = [
      for (final status in WorkOrderRules.benchOrder)
        if (ages[status] case final days?)
          ListTile(
            dense: true,
            tileColor: status == WoStatus.awaitingRepair ? colorScheme.primaryContainer : null,
            textColor: status == WoStatus.awaitingRepair ? colorScheme.onPrimaryContainer : null,
            title: Text(TechStrings.statuses[status]!),
            subtitle: Text(
              days.length == 1
                  ? TechStrings.daysAgo(days.single)
                  : 'a mais antiga ${TechStrings.daysAgo(days.reduce((a, b) => a > b ? a : b))}',
            ),
            trailing: Text('${days.length}', style: textTheme.titleMedium),
            onTap: () => context.push(Routes.workOrdersIn(status)),
          ),
    ];
    return HomeSection(
      title: 'Bancada',
      children: rows.isEmpty ? const [ListTile(title: Text('Sem reparações em curso.'))] : rows,
    );
  }
}
