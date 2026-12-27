import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/alerts/alert_rules.dart';
import '../../domain/parts/closure_rules.dart';
import '../../domain/payments/payment_rules.dart';
import '../../domain/workorders/work_order_rules.dart';
import '../providers.dart';
import '../strings.dart';
import 'device_icon.dart';

/// "encomenda atrasada", "parada há 16 dias" or "pronta há 8 dias" (RF-TECH-53, 54, 85), or how long
/// it has been in its state. The warnings are bold, not only coloured.
class StateAge extends ConsumerWidget {
  const StateAge(this.order, {super.key, this.prefix = ''});

  final TechWorkOrder order;
  final String prefix;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final day = ref.watch(todayProvider);
    final days = ref.watch(alertDaysProvider);
    bool has(AlertKind kind) => AlertRules.has(kind, order, today: day, days: days);
    final ago = TechStrings.daysAgo(WorkOrderRules.daysInState(order, day));
    final warning = has(AlertKind.partOrderLate)
        ? 'encomenda atrasada'
        : has(AlertKind.woStalled)
        ? 'parada $ago'
        : has(AlertKind.woReadyNotPicked)
        ? 'pronta $ago'
        : PaymentRules.isOverdue(order)
        ? 'por pagar'
        : PaymentRules.owesDeposit(order)
        ? 'sinal por devolver'
        : order.status == WoStatus.closed && ClosureRules.needsDecision(order)
        ? 'peças por decidir'
        : ClosureRules.awaitsRefund(order)
        ? 'reembolso por receber'
        : null;
    return Text.rich(
      TextSpan(
        text: prefix,
        children: [
          TextSpan(
            text: warning ?? ago,
            style: warning == null
                ? null
                : TextStyle(color: Theme.of(context).colorScheme.error, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

/// A work order on the bench.
class WorkOrderTile extends StatelessWidget {
  const WorkOrderTile(this.order, {super.key, required this.clientName, required this.onTap});

  final Doc<TechWorkOrder> order;

  /// The name today, not the one at intake.
  final String? clientName;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final TechWorkOrder(:deviceSnapshot, :clientSnapshot, :status, :closure) = order.value;
    return ListTile(
      leading: Icon(deviceIcon(deviceSnapshot.category), color: Theme.of(context).colorScheme.primary),
      title: Row(
        children: [
          Flexible(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: WorkOrderRules.number(order.value),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  TextSpan(text: '  ${TechStrings.snapshotName(deviceSnapshot)}'),
                ],
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (order.pending) const PendingIcon(),
        ],
      ),
      subtitle: StateAge(
        order.value,
        prefix: [
          clientName ?? clientSnapshot.name,
          if (status == WoStatus.closed && closure != null) TechStrings.closure(closure),
          // Only for the owner, like the rest of the bench.
          if (status == WoStatus.closed)
            if (PaymentRules.profit(order.value) case final profit? when !profit.isZero)
              'prejuízo ${PtFormat.money(-profit)}',
          '',
        ].join(' · '),
      ),
      onTap: onTap,
    );
  }
}

/// A work order in the history of a client or a device (RF-TECH-05).
class WorkOrderHistoryTile extends StatelessWidget {
  const WorkOrderHistoryTile(this.order, {super.key, required this.onTap, this.hasDevice = true});

  final Doc<TechWorkOrder> order;
  final VoidCallback onTap;
  final bool hasDevice;

  @override
  Widget build(BuildContext context) {
    final TechWorkOrder(:status, :receivedOn, :deliveredOn, :finalPriceCents, :resolution, :closure) = order.value;
    final end = deliveredOn ?? closure?.closedOn;
    return ListTile(
      leading: const Icon(Icons.build_outlined),
      title: Row(
        children: [
          Flexible(
            child: Text(
              '${WorkOrderRules.number(order.value)} · ${TechStrings.statuses[status]}',
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (order.pending) const PendingIcon(),
        ],
      ),
      subtitle: Text(
        [
          if (hasDevice) TechStrings.snapshotName(order.value.deviceSnapshot),
          [
            PtFormat.date(receivedOn) + (end == null ? '' : ' a ${PtFormat.date(end)}'),
            if (finalPriceCents != null && deliveredOn != null) PtFormat.money(finalPriceCents),
          ].join(' · '),
          if (closure != null) TechStrings.closure(closure) else ?resolution,
        ].join('\n'),
        maxLines: 5,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}
