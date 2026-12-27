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
import '../../app/widgets/work_order_tiles.dart';
import '../../domain/parts/closure_rules.dart';
import '../../domain/parts/part_rules.dart';
import '../../domain/payments/payment_rules.dart';
import '../../domain/workorders/work_order_rules.dart';

/// The workbench: work orders by state (RF-TECH-11).
class BenchPage extends ConsumerStatefulWidget {
  const BenchPage({super.key});

  @override
  ConsumerState<BenchPage> createState() => _BenchPageState();
}

enum _View { open, delivered, closed }

/// Whatever the tab: also those of a repair already finished.
enum _Only {
  receivable('Por receber', Icons.payments_outlined),
  late('Encomendas atrasadas', Icons.local_shipping_outlined),
  undecided('Peças por decidir', Icons.inventory_2_outlined),
  refunds('Reembolsos por receber', Icons.assignment_return_outlined);

  const _Only(this.label, this.icon);

  final String label;
  final IconData icon;

  /// RF-TECH-51, 85, 13 and 70.
  bool has(TechWorkOrder order) => switch (this) {
    receivable => PaymentRules.receivable(order) != null,
    late => PartRules.hasLateOrder(order, today()),
    undecided => order.status == WoStatus.closed && ClosureRules.needsDecision(order),
    refunds => ClosureRules.awaitsRefund(order),
  };
}

class _BenchPageState extends ConsumerState<BenchPage> {
  /// What waits for the owner comes first; the rest follows the life of a repair.
  static const _openStates = [
    WoStatus.awaitingRepair,
    WoStatus.received,
    WoStatus.diagnosing,
    WoStatus.awaitingApproval,
    WoStatus.awaitingParts,
    WoStatus.repairing,
    WoStatus.inWarranty,
    WoStatus.ready,
  ];

  final _query = TextEditingController();
  _View _view = _View.open;
  DeviceCategory? _category;

  final _only = <_Only>{};

  bool get _isEverywhere => _only.isNotEmpty || _query.text.trim().isNotEmpty;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _open(String route) {
    FocusScope.of(context).unfocus();
    unawaited(context.push(route));
  }

  /// A search looks everywhere, also in what is finished.
  List<WoStatus> get _states => [
    if (_isEverywhere || _view == _View.open) ..._openStates,
    if (_isEverywhere || _view == _View.delivered) WoStatus.delivered,
    if (_isEverywhere || _view == _View.closed) WoStatus.closed,
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Bancada'), actions: [_filter()]),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: () => _open(Routes.newWorkOrder()),
      icon: const Icon(Icons.add),
      label: const Text(TechStrings.newWorkOrder),
    ),
    body: AsyncDocs(
      value: ref.watch(workOrdersProvider),
      builder: (context, orders) {
        if (orders.docs.isEmpty && orders.invalid == 0) return const _Empty();
        final clients = ref.watch(clientsProvider).value;
        String? clientName(TechWorkOrder order) => clients?.find(order.clientId)?.value.name;
        final found = [
          ...orders.docs.where(
            (order) =>
                _only.every((only) => only.has(order.value)) &&
                (_category == null || order.value.deviceSnapshot.category == _category) &&
                WorkOrderRules.matches(order.value, _query.text, clientName: clientName(order.value)),
          ),
        ];
        final rows = <Widget>[
          for (final status in _states)
            if ([...found.where((order) => order.value.status == status)] case final group when group.isNotEmpty) ...[
              _StateHeader(status, group.length),
              // On the bench the ones that wait longer come first; the finished ones, the newest first.
              for (final order in WorkOrderRules.isOpen(status) ? group.reversed : group)
                WorkOrderTile(
                  order,
                  clientName: clientName(order.value),
                  onTap: () => _open(Routes.workOrder(order.id)),
                ),
            ],
        ];
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: _SearchField(controller: _query, onChanged: () => setState(() {})),
            ),
            if (!_isEverywhere)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<_View>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: _View.open, label: Text('Em curso')),
                      ButtonSegment(value: _View.delivered, label: Text('Entregues')),
                      ButtonSegment(value: _View.closed, label: Text('Concluídas')),
                    ],
                    selected: {_view},
                    onSelectionChanged: (views) => setState(() => _view = views.single),
                  ),
                ),
              ),
            if (_category case final category?)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: InputChip(
                    avatar: Icon(deviceIcon(category)),
                    label: Text(TechStrings.categories[category]!),
                    onDeleted: () => setState(() => _category = null),
                    deleteButtonTooltipMessage: 'Todas as categorias',
                  ),
                ),
              ),
            for (final only in _Only.values)
              if (_only.contains(only))
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: InputChip(
                      avatar: Icon(only.icon),
                      label: Text(
                        only == _Only.receivable
                            ? '${only.label}: '
                                  '${PtFormat.money(Money.sum(found.map((order) => PaymentRules.receivable(order.value)!)))}'
                            : only.label,
                      ),
                      onDeleted: () => setState(() => _only.remove(only)),
                      deleteButtonTooltipMessage: 'Todas as reparações',
                    ),
                  ),
                ),
            InvalidNotice(orders.invalid),
            Expanded(
              child: rows.isEmpty
                  ? const Center(child: Text('Nenhuma reparação encontrada.'))
                  // The last one stays clear of the button.
                  : ListView.builder(
                      padding: const EdgeInsets.only(bottom: 88),
                      itemCount: rows.length,
                      itemBuilder: (context, index) => rows[index],
                    ),
            ),
          ],
        );
      },
    ),
  );

  Widget _filter() => PopupMenuButton<DeviceCategory?>(
    icon: Badge(isLabelVisible: _only.isNotEmpty || _category != null, child: const Icon(Icons.filter_list)),
    tooltip: 'Filtrar',
    onSelected: (category) => setState(() => _category = category == _category ? null : category),
    itemBuilder: (context) => [
      for (final only in _Only.values)
        CheckedPopupMenuItem(
          onTap: () => setState(() => _only.contains(only) ? _only.remove(only) : _only.add(only)),
          checked: _only.contains(only),
          child: Text(only.label),
        ),
      const PopupMenuDivider(),
      for (final MapEntry(key: category, value: label) in TechStrings.categories.entries)
        CheckedPopupMenuItem(value: category, checked: category == _category, child: Text(label)),
    ],
  );
}

class _StateHeader extends StatelessWidget {
  const _StateHeader(this.status, this.count);

  final WoStatus status;
  final int count;

  @override
  Widget build(BuildContext context) {
    final ThemeData(:colorScheme, :textTheme) = Theme.of(context);
    final isNext = status == WoStatus.awaitingRepair;
    return Semantics(
      header: true,
      container: true,
      child: Container(
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        color: isNext ? colorScheme.primaryContainer : null,
        child: Text(
          '${TechStrings.statuses[status]} · $count',
          style: textTheme.titleMedium?.copyWith(color: isNext ? colorScheme.onPrimaryContainer : null),
        ),
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({required this.controller, required this.onChanged});

  final TextEditingController controller;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    textInputAction: TextInputAction.search,
    decoration: InputDecoration(
      labelText: 'Número, cliente ou equipamento',
      prefixIcon: const Icon(Icons.search),
      suffixIcon: controller.text.isEmpty
          ? null
          : IconButton(
              icon: const Icon(Icons.close),
              tooltip: 'Limpar pesquisa',
              onPressed: () {
                controller.clear();
                onChanged();
              },
            ),
    ),
    onChanged: (_) => onChanged(),
  );
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(32, 32, 32, 88),
      child: Column(
        children: [
          const Text(
            'Ainda não há reparações. A primeira recebe o número WO-0001. Se quiser continuar outra numeração, '
            'escolha o número antes de a criar.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          TextButton(onPressed: () => context.push(Routes.settings), child: const Text('Escolher o primeiro número')),
        ],
      ),
    ),
  );
}
