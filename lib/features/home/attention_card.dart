import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/routes.dart';
import '../../app/widgets/bench_filter_icon.dart';
import '../../domain/alerts/alert_rules.dart';
import '../../domain/workorders/bench_filter.dart';

/// What needs the owner: one line for each matter, with its list one tap away (RF-TECH-90, RF-HUB-42).
class AttentionCard extends ConsumerWidget {
  const AttentionCard(this.orders, {super.key});

  final DocList<TechWorkOrder> orders;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(todayProvider);
    final days = ref.watch(alertDaysProvider);
    final values = [for (final order in orders.docs) order.value];
    final waiting = values
        .where((order) => AlertRules.has(AlertKind.woReadyNotPicked, order, today: today, days: days))
        .length;
    final stalledClaims = [
      ...?ref
          .watch(claimsProvider)
          .value
          ?.docs
          .where((claim) => AlertRules.isStalled(claim.value, today: today, days: days)),
    ].length;
    final scheme = Theme.of(context).colorScheme;
    final tiles = [
      ...uploadNotices(
        context,
        ref,
        words: (one: 'ficheiro', many: 'ficheiros', sent: 'enviado'),
        openUploads: () => context.push(Routes.files),
      ),
      for (final filter in BenchFilter.attention)
        if (values.where((order) => filter.has(order, today: today, days: days)).length case final count when count > 0)
          ListTile(
            leading: Icon(
              benchFilterIcon(filter),
              color: filter == BenchFilter.arriving || filter == BenchFilter.ready && waiting == 0
                  ? scheme.primary
                  : scheme.error,
            ),
            title: Text(_title(filter, count)),
            subtitle: filter == BenchFilter.ready && waiting > 0
                ? Text(
                    '$waiting há ${_atLeast(days.readyDays)}',
                    style: TextStyle(color: scheme.error, fontWeight: FontWeight.w600),
                  )
                : filter == BenchFilter.stalled
                ? Text('Há ${_atLeast(days.stalledDays)} no mesmo estado')
                : null,
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Routes.filteredWorkOrders(filter)),
          ),
      if (stalledClaims > 0)
        ListTile(
          leading: Icon(Icons.assignment_late_outlined, color: scheme.error),
          title: Text(stalledClaims == 1 ? '1 reclamação parada' : '$stalledClaims reclamações paradas'),
          subtitle: Text('Há ${_atLeast(AlertRules.claimStalledDays(days))} sem novidades do fornecedor'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push(Routes.claims),
        ),
    ];
    return HomeSection(
      title: 'Atenção',
      children: [
        ...tiles,
        if (tiles.isEmpty)
          ListTile(
            leading: Icon(Icons.check_circle_outline, color: scheme.primary),
            title: const Text('Nada pendente'),
          ),
      ],
    );
  }

  static String _atLeast(int days) => '$days ${days == 1 ? 'dia' : 'dias'} ou mais';

  static String _title(BenchFilter filter, int count) =>
      '$count ${switch (filter) {
        BenchFilter.ready => count == 1 ? 'pronta por levantar' : 'prontas por levantar',
        BenchFilter.unpaid => count == 1 ? 'entregue por pagar' : 'entregues por pagar',
        BenchFilter.depositToRefund => count == 1 ? 'sinal por devolver' : 'sinais por devolver',
        BenchFilter.late => 'com encomenda atrasada',
        BenchFilter.arriving => 'com peças previstas para hoje',
        BenchFilter.stalled => count == 1 ? 'parada' : 'paradas',
        BenchFilter.undecided => count == 1 ? 'cancelada com peças por decidir' : 'canceladas com peças por decidir',
        BenchFilter.receivable || BenchFilter.refunds => throw StateError('not under "Atenção"'),
      }}';
}
