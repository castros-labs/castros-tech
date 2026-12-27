import 'dart:async';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/routes.dart';
import '../../app/strings.dart';
import '../../app/widgets/period_bar.dart';
import '../../app/widgets/quote_views.dart';
import '../../app/widgets/section_title.dart';
import '../../domain/profit/period.dart';
import '../../domain/profit/profit.dart';
import '../../domain/workorders/work_order_rules.dart';

/// "Lucro" (RF-TECH-29, 30, 51, 52): a month or a year, with every amount that it is made of. Only for
/// the owner.
class ProfitPage extends ConsumerStatefulWidget {
  const ProfitPage({super.key});

  @override
  ConsumerState<ProfitPage> createState() => _ProfitPageState();
}

class _ProfitPageState extends ConsumerState<ProfitPage> {
  Period _period = Period.month(today().yearMonth);

  void _show(Period period) => setState(() => _period = period);

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Lucro')),
    body: AsyncDocs(
      value: ref.watch(workOrdersProvider),
      builder: (context, orders) => AsyncDocs(
        value: ref.watch(overheadsProvider),
        builder: (context, expenses) => AsyncDocs(
          value: ref.watch(claimsProvider),
          builder: (context, claims) {
            final spent = [for (final expense in expenses.docs) expense.value];
            final profit = Profit.of(orders.docs, spent, claims.docs, _period);
            final isYear = _period.month == null;
            return ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, label: Text('Mês')),
                      ButtonSegment(value: true, label: Text('Ano')),
                    ],
                    selected: {isYear},
                    onSelectionChanged: (choice) =>
                        _show(choice.single ? Period.year(_period.year) : _monthOf(_period)),
                  ),
                ),
                PeriodBar(period: _period, onChanged: _show),
                InvalidNotice(orders.invalid + expenses.invalid + claims.invalid),
                _Figures(profit, onOverhead: isYear ? null : _openOverheads),
                if (isYear)
                  ..._months(orders, spent, claims)
                else if (profit.entries.isNotEmpty) ...[
                  const SectionTitle('Reparações'),
                  for (final entry in profit.entries) _EntryTile(entry),
                ],
              ],
            );
          },
        ),
      ),
    ),
  );

  /// The month to start with: this one, or the last one of a past year.
  static Period _monthOf(Period year) {
    final now = today().yearMonth;
    return Period.month(year.year == now.year ? now : YearMonth(year.year, 12));
  }

  void _openOverheads() => unawaited(context.push(Routes.overheadsOf(YearMonth(_period.year, _period.month!))));

  List<Widget> _months(DocList<TechWorkOrder> orders, List<TechOverheadExpense> spent, DocList<TechClaim> claims) {
    final months = [
      for (var month = 12; month >= 1; month--)
        if (Period.month(YearMonth(_period.year, month)) case final period)
          (period: period, profit: Profit.of(orders.docs, spent, claims.docs, period)),
    ].where((month) => !month.profit.isEmpty);
    return [
      if (months.isNotEmpty) const SectionTitle('Por mês'),
      for (final (:period, :profit) in months)
        ListTile(
          title: Text(TechStrings.period(period)),
          subtitle: Text(_deliveries(profit.deliveredCount)),
          trailing: Text(PtFormat.money(profit.total), style: Theme.of(context).textTheme.bodyLarge),
          onTap: () => _show(period),
        ),
    ];
  }
}

String _deliveries(int count) => count == 1 ? '1 entregue' : '$count entregues';

class _Figures extends StatelessWidget {
  const _Figures(this.profit, {required this.onOverhead});

  final Profit profit;
  final VoidCallback? onOverhead;

  static String _cost(Money cost) => PtFormat.money(-cost);

  @override
  Widget build(BuildContext context) {
    final Profit(
      :revenue,
      :parts,
      :shipping,
      :warranty,
      :closedLoss,
      :overhead,
      :undecidedCount,
      :byCategory,
      :average,
      :deliveredCount,
    ) = profit;
    if (profit.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: Text('Nada entregue nem gasto neste período.', textAlign: TextAlign.center)),
      );
    }
    final categories = byCategory.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AmountRow('Lucro', PtFormat.money(profit.total), isStrong: true),
        const Divider(),
        AmountRow('Faturação', PtFormat.money(revenue)),
        AmountRow('Peças', _cost(parts)),
        AmountRow('Portes e devoluções', _cost(shipping)),
        AmountRow('Garantias e reclamações', _cost(warranty)),
        AmountRow('Reparações canceladas', _cost(closedLoss)),
        AmountRow(TechStrings.overheads, _cost(overhead)),
        if (undecidedCount > 0)
          Semantics(
            container: true,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                undecidedCount == 1
                    ? '1 cancelada ainda tem peças por decidir: o valor pode mudar.'
                    : '$undecidedCount canceladas ainda têm peças por decidir: o valor pode mudar.',
              ),
            ),
          ),
        if (onOverhead != null && !overhead.isZero)
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: TextButton(onPressed: onOverhead, child: const Text('Ver consumíveis e ferramentas')),
            ),
          ),
        if (deliveredCount > 0) ...[
          const SectionTitle('Entregues'),
          for (final MapEntry(key: category, value: count) in categories)
            AmountRow(TechStrings.categories[category]!, '$count'),
          AmountRow('Lucro médio por reparação', PtFormat.money(average!)),
        ],
      ],
    );
  }
}

class _EntryTile extends StatelessWidget {
  const _EntryTile(this.entry);

  final ProfitEntry entry;

  @override
  Widget build(BuildContext context) {
    final (:order, :claim, :kind, :on, :amount) = entry;
    final waits = order != null && !Profit.reworkCost(order.value).isZero && Profit.reworkDay(order.value) == null;
    return ListTile(
      title: Text(
        [
          if (order != null) WorkOrderRules.number(order.value),
          claim?.value.partName ?? (order == null ? '' : TechStrings.snapshotName(order.value.deviceSnapshot)),
        ].where((text) => text.isNotEmpty).join(' · '),
      ),
      subtitle: Text(
        [
          switch (kind) {
            ProfitEntryKind.delivered => 'Entregue a ${PtFormat.date(on)}',
            ProfitEntryKind.warranty => 'Custos de garantia, ${PtFormat.date(on)}',
            ProfitEntryKind.cancelled => 'Cancelada a ${PtFormat.date(on)}',
            ProfitEntryKind.claim =>
              '${amount.isNegative ? 'Portes de uma reclamação' : 'Reembolso do fornecedor'}, ${PtFormat.date(on)}',
          },
          if (kind == ProfitEntryKind.delivered && waits) 'Os custos da garantia contam quando a voltar a entregar',
        ].join('\n'),
      ),
      trailing: Text(PtFormat.money(amount), style: Theme.of(context).textTheme.bodyLarge),
      onTap: () => unawaited(context.push(claim == null ? Routes.workOrder(order!.id) : Routes.claim(claim.id))),
    );
  }
}
