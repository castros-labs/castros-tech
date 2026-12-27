import 'dart:async';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/routes.dart';
import '../../app/strings.dart';
import '../../app/widgets/contact_buttons.dart';
import '../../app/widgets/device_icon.dart';
import '../../app/widgets/feedback.dart';
import '../../app/widgets/missing_page.dart';
import '../../app/widgets/section_title.dart';
import '../../app/widgets/unlock_code_card.dart';
import '../../app/widgets/work_order_tiles.dart';
import '../../domain/workorders/quote_rules.dart';
import '../../domain/workorders/work_order_rules.dart';
import 'closure_section.dart';
import 'document_section.dart';
import 'part_flow.dart';
import 'parts_section.dart';
import 'payment_section.dart';
import 'photo_section.dart';
import 'quote_section.dart';
import 'status_flow.dart';

/// A work order: its state and what to do next, the client, the device and the work done.
class WorkOrderPage extends ConsumerStatefulWidget {
  const WorkOrderPage(this.id, {super.key});

  final String id;

  @override
  ConsumerState<WorkOrderPage> createState() => _WorkOrderPageState();
}

class _WorkOrderPageState extends ConsumerState<WorkOrderPage> {
  bool _deleting = false;

  Future<void> _delete(TechWorkOrder order) async {
    final confirmed = await confirm(
      context,
      title: 'Eliminar ${WorkOrderRules.number(order)}?',
      body: [
        if (order.woNumber != null) 'O número não volta a ser usado.',
        if (order.photoCount > 0) 'As fotografias também são apagadas.',
        'O cliente e o equipamento ficam. Não é possível desfazer.',
      ].join(' '),
      action: TechStrings.delete,
    );
    if (!confirmed || !mounted) return;
    setState(() => _deleting = true);
    final deleted = await attempt(context, () => ref.read(orderFilesProvider).deleteOrder(widget.id));
    if (!mounted) return;
    if (deleted) {
      showMessage(context, 'Reparação eliminada');
      context.pop();
    } else {
      setState(() => _deleting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Kept from here: its sections leave the list when they are scrolled away or a keyboard opens in a
    // page above, and a change would find nothing.
    ref
      ..listen(partsProvider(widget.id), (_, _) {})
      ..listen(bridgeEventsProvider(widget.id), (_, _) {})
      ..listen(stockProvider, (_, _) {})
      ..listen(photosProvider(widget.id), (_, _) {})
      ..listen(documentsProvider(widget.id), (_, _) {});
    return AsyncDocs(
      value: ref.watch(workOrdersProvider),
      builder: (context, orders) {
        final order = orders.find(widget.id);
        if (order == null) return const MissingPage('Esta reparação já não existe.');
        return Scaffold(
          appBar: AppBar(
            title: Text(WorkOrderRules.number(order.value)),
            actions: [
              if (order.pending) const PendingIcon(),
              IconButton(
                icon: const Icon(Icons.edit_outlined),
                tooltip: TechStrings.edit,
                onPressed: () => context.push(Routes.editWorkOrder(order.id)),
              ),
              // Only one created by mistake: later it is finished as cancelled.
              if (order.value.status == WoStatus.received)
                PopupMenuButton<void>(
                  enabled: !_deleting,
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      onTap: () => unawaited(_delete(order.value)),
                      child: const Text('Eliminar reparação'),
                    ),
                  ],
                ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              if (_deleting) const LinearProgressIndicator(),
              _State(order),
              _Client(order.value),
              _Device(order),
              QuoteSection(order),
              PartsSection(order),
              ClosureSection(order),
              PaymentSection(order),
              PhotoSection(order),
              DocumentSection(order),
              _Work(order.value),
              _History(order.value),
            ],
          ),
        );
      },
    );
  }
}

class _State extends ConsumerWidget {
  const _State(this.order);

  final Doc<TechWorkOrder> order;

  String _action(WoStatus to) => switch (to) {
    WoStatus.ready => 'Marcar como Pronta',
    WoStatus.delivered => 'Entregar',
    WoStatus.awaitingApproval when order.value.quoteDraft != null => 'Continuar orçamento',
    WoStatus.awaitingApproval when order.value.quote == null => 'Emitir orçamento',
    _ => 'Passar a ${TechStrings.statuses[to]}',
  };

  Future<void> _choose(BuildContext context, WidgetRef ref) async {
    final options = WorkOrderRules.options(order.value);
    final to = await showModalBottomSheet<WoStatus>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionTitle('Mudar estado'),
            for (final status in options)
              ListTile(
                leading: Icon(
                  status == WoStatus.closed
                      ? Icons.block
                      : WorkOrderRules.isBack(order.value, status)
                      ? Icons.undo
                      : Icons.arrow_forward,
                ),
                title: Text(TechStrings.statuses[status]!),
                subtitle: status == WoStatus.closed
                    ? const Text('Cancelada, com motivo')
                    : WorkOrderRules.isBack(order.value, status)
                    ? const Text('Voltar atrás, com motivo')
                    : null,
                onTap: () => Navigator.pop(context, status),
              ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
    if (to != null && context.mounted) await changeStatus(context, ref, order, to);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = order.value;
    final TechWorkOrder(:status, :closure, :warrantyReopenCount) = value;
    final next = WorkOrderRules.next(value);
    final isPending = status == WoStatus.awaitingApproval && QuoteRules.isPending(value);
    final phone = ref.watch(clientsProvider).value?.find(value.clientId)?.value.phoneE164;
    // What is missing before the usual next step.
    final toBuy = status == WoStatus.awaitingParts
        ? partsToBuy(ref.watch(partsProvider(order.id)).value?.docs ?? const [])
        : const <Doc<TechPart>>[];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            container: true,
            child: Text(TechStrings.statuses[status]!, style: Theme.of(context).textTheme.headlineSmall),
          ),
          StateAge(value),
          if (closure != null) Text(TechStrings.closure(closure)),
          if (warrantyReopenCount > 0)
            Text('Garantia: ${warrantyReopenCount == 1 ? '1 reabertura' : '$warrantyReopenCount reaberturas'}'),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              if (isPending) ...[
                FilledButton(onPressed: () => approveQuote(context, ref, order), child: const Text('Cliente aprovou')),
                FilledButton.tonal(
                  onPressed: () => declineQuote(context, ref, order),
                  child: const Text('Cliente recusou'),
                ),
              ] else if (toBuy.isNotEmpty)
                FilledButton(
                  onPressed: () => buyParts(context, ref, order.id, toBuy),
                  child: const Text('Encomendar peças'),
                )
              else if (next != null)
                FilledButton(onPressed: () => changeStatus(context, ref, order, next), child: Text(_action(next))),
              if (status == WoStatus.closed)
                FilledButton(
                  onPressed: () => changeStatus(context, ref, order, WorkOrderRules.beforeClosing(value)),
                  child: const Text('Reabrir'),
                )
              else if (status == WoStatus.delivered)
                FilledButton.tonal(
                  onPressed: () => changeStatus(context, ref, order, WoStatus.inWarranty),
                  child: const Text('Voltou em garantia'),
                ),
              if (status == WoStatus.ready && phone != null)
                FilledButton.tonalIcon(
                  onPressed: () => openWhatsApp(context, phone, text: TechStrings.readyMessage(value)),
                  icon: const Icon(Icons.chat_outlined),
                  label: const Text('Avisar cliente'),
                ),
              if (status != WoStatus.closed)
                OutlinedButton(onPressed: () => _choose(context, ref), child: const Text('Mudar estado')),
            ],
          ),
        ],
      ),
    );
  }
}

class _Client extends ConsumerWidget {
  const _Client(this.order);

  final TechWorkOrder order;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final client = ref.watch(clientsProvider).value?.find(order.clientId);
    final phone = client?.value.phoneE164;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Cliente'),
        ListTile(
          leading: const Icon(Icons.person_outline),
          title: Text(client?.value.name ?? order.clientSnapshot.name),
          subtitle: phone == null ? null : Text(TechStrings.phone(phone)),
          trailing: client == null ? null : const Icon(Icons.chevron_right),
          onTap: client == null ? null : () => context.push(Routes.client(client.id)),
        ),
        if (phone != null) ContactButtons(phone),
      ],
    );
  }
}

class _Device extends ConsumerWidget {
  const _Device(this.order);

  final Doc<TechWorkOrder> order;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final TechWorkOrder(:deviceId, :deviceSnapshot) = order.value;
    final device = ref.watch(devicesProvider).value?.find(deviceId);
    final code = device?.value.unlockCode;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Equipamento'),
        ListTile(
          leading: Icon(deviceIcon(deviceSnapshot.category)),
          title: Text(device == null ? TechStrings.snapshotName(deviceSnapshot) : TechStrings.deviceName(device.value)),
          subtitle: Text([TechStrings.categories[deviceSnapshot.category]!, ?device?.value.serialOrImei].join(' · ')),
          trailing: device == null ? null : const Icon(Icons.chevron_right),
          onTap: device == null ? null : () => context.push(Routes.device(device.id)),
        ),
        if (device != null)
          // A new code starts hidden, whoever changed it.
          UnlockCodeCard(key: ValueKey((code?.value, code?.updatedAt)), device: device, workOrderId: order.id),
      ],
    );
  }
}

class _Work extends StatelessWidget {
  const _Work(this.order);

  final TechWorkOrder order;

  @override
  Widget build(BuildContext context) {
    final TechWorkOrder(
      :reportedProblem,
      :visibleDamage,
      :diagnosis,
      :resolution,
      :receivedOn,
      :deliveredOn,
      :redeliveredOn,
      :finalPriceCents,
      :repairWarranty,
    ) = order;
    final TechRepairWarranty(:enabled, :days, :until) = repairWarranty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Reparação'),
        _Field('Problema', reportedProblem),
        _Field('Danos visíveis', visibleDamage),
        _Field('Diagnóstico', diagnosis),
        _Field('Resolução', resolution),
        _Field('Valor final', finalPriceCents == null ? null : PtFormat.money(finalPriceCents)),
        _Field('Recebida', PtFormat.date(receivedOn)),
        _Field('Entregue', deliveredOn == null ? null : PtFormat.date(deliveredOn)),
        _Field('Entregue outra vez', redeliveredOn == null ? null : PtFormat.date(redeliveredOn)),
        _Field(
          'Garantia da reparação',
          !enabled
              ? 'Sem garantia'
              : until != null
              ? '$days dias, até ${PtFormat.date(until)}'
              : '$days dias, a contar da entrega',
        ),
      ],
    );
  }
}

/// Label above its text. Nothing when there is no text.
class _Field extends StatelessWidget {
  const _Field(this.label, this.text);

  final String label;
  final String? text;

  @override
  Widget build(BuildContext context) {
    final text = this.text;
    if (text == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            Text(text, style: theme.textTheme.bodyLarge),
          ],
        ),
      ),
    );
  }
}

/// Every change of state and how long each one lasted (RF-TECH-10).
class _History extends StatelessWidget {
  const _History(this.order);

  final TechWorkOrder order;

  static String _duration(Duration time) => switch (time) {
    Duration(:final inDays) when inDays >= 1 => inDays == 1 ? '1 dia' : '$inDays dias',
    Duration(:final inHours) when inHours >= 1 => '$inHours h',
    Duration(:final inMinutes) when inMinutes >= 1 => '$inMinutes min',
    _ => 'menos de 1 min',
  };

  static String _time(DateTime at) {
    final local = at.toLocal();
    final minutes = local.minute.toString().padLeft(2, '0');
    return '${PtFormat.date(WorkOrderRules.dayOf(at))} às ${local.hour.toString().padLeft(2, '0')}:$minutes';
  }

  @override
  Widget build(BuildContext context) {
    final history = WorkOrderRules.history(order);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Histórico'),
        for (final (index, change) in history.indexed.toList().reversed)
          ListTile(
            leading: Icon(index == history.length - 1 ? Icons.radio_button_checked : Icons.radio_button_off),
            title: Text(TechStrings.statuses[change.status]!),
            subtitle: Text(
              [
                [
                  _time(change.at),
                  if (index < history.length - 1) _duration(history[index + 1].at.difference(change.at)),
                ].join(' · '),
                ?change.note,
              ].join('\n'),
            ),
          ),
      ],
    );
  }
}
