import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/routes.dart';
import '../../domain/home/month_comparison.dart';
import '../../domain/payments/payment_rules.dart';
import '../../domain/workorders/bench_filter.dart';

/// "Este mês" against the same day of the previous one (RF-TECH-51). The amounts are only for the owner:
/// the eye of the page hides them.
class MonthCard extends ConsumerWidget {
  const MonthCard(this.orders, {super.key});

  final DocList<TechWorkOrder> orders;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(todayProvider);
    final isHidden = ref.watch(hideAmountsProvider);
    final title = 'Este mês · ${PtFormat.monthName(today.month)}';
    final expenses = ref.watch(overheadsProvider).value;
    final claims = ref.watch(claimsProvider).value;
    if (expenses == null || claims == null) {
      return HomeSection(
        title: title,
        children: const [Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: LinearProgressIndicator())],
      );
    }

    final MonthComparison(:current, :previous, :previousMonth) = MonthComparison.of(
      orders.docs,
      [for (final expense in expenses.docs) expense.value],
      claims.docs,
      today,
    );
    final receivable = Money.sum(orders.docs.map((order) => PaymentRules.receivable(order.value) ?? Money.zero));
    final more = previous == null ? null : current.deliveredCount - previous.deliveredCount;

    Widget amount(String label, Money? value, Money? before) => _Figure(
      label,
      value == null ? '—' : PtFormat.money(value),
      isHidden: isHidden && value != null,
      comparison: value == null || before == null ? null : Comparison.amount(value - before, previousMonth),
      onTap: () => context.push(Routes.profit),
    );

    return HomeSection(
      title: title,
      children: [
        _Figure(
          'Entregues',
          '${current.deliveredCount}',
          comparison: more == null ? null : Comparison.of(more, '${more.abs()}', previousMonth),
          onTap: () => context.push(Routes.profit),
        ),
        amount('Faturação', current.revenue, previous?.revenue),
        amount('Lucro', current.total, previous?.total),
        amount('Lucro médio por reparação', current.average, previous?.average),
        _Figure(
          'Por receber agora',
          PtFormat.money(receivable),
          isHidden: isHidden,
          onTap: () => context.push(Routes.filteredWorkOrders(BenchFilter.receivable)),
        ),
      ],
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure(this.label, this.value, {required this.onTap, this.comparison, this.isHidden = false});

  final String label;
  final String value;

  /// Null when there is nothing to compare with.
  final String? comparison;
  final bool isHidden;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    title: Text(label),
    subtitle: comparison == null || isHidden ? null : Text(comparison!),
    trailing: PrivateText(value, isHidden: isHidden, style: Theme.of(context).textTheme.titleMedium),
    onTap: onTap,
  );
}
