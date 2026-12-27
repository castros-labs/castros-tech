import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/strings.dart';
import '../../app/widgets/contact_buttons.dart';
import '../../app/widgets/quote_views.dart';
import '../../app/widgets/section_title.dart';
import '../../domain/parts/closure_rules.dart';
import '../../domain/parts/part_rules.dart';
import '../../domain/payments/payment_rules.dart';
import '../../domain/suppliers/supplier_rules.dart';
import '../../domain/workorders/work_order_rules.dart';
import 'closure_flow.dart';

/// What was sent back to the suppliers and, once cancelled, the loss (RF-TECH-13, 28, 70). Only for
/// the owner.
class ClosureSection extends ConsumerWidget {
  const ClosureSection(this.order, {super.key});

  final Doc<TechWorkOrder> order;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shipments = order.value.returnShipments ?? const {};
    final isClosed = order.value.status == WoStatus.closed;
    final parts = ref.watch(partsProvider(order.id)).value?.docs ?? const [];
    // Added up from the parts: the sums in the work order can be behind.
    final cost = PaymentRules.cost(PartRules.withCosts(order.value, parts.map((part) => part.value)));
    final hasLoss = isClosed && !(cost.parts + cost.shipping + cost.returnShipping).isZero;
    final isUndecided =
        ClosureRules.needsDecision(order.value) && parts.any((part) => PartRules.isUndecided(part.value));
    if (shipments.isEmpty && !hasLoss) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(shipments.isEmpty ? 'Prejuízo' : 'Devoluções ao fornecedor'),
        for (final number in shipments.keys.toList()..sort())
          Semantics(container: true, child: _ShipmentTile(order, number, shipments[number]!, parts)),
        if (isUndecided)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Falta dizer o destino das peças compradas. Até lá, contam todas no prejuízo.'),
                const SizedBox(height: 8),
                FilledButton.tonal(
                  onPressed: () => decideParts(context, ref, order),
                  child: const Text('Decidir peças'),
                ),
              ],
            ),
          ),
        if (hasLoss)
          ExpansionTile(
            leading: const Icon(Icons.visibility_off_outlined),
            title: const Text('Só para si'),
            subtitle: const Text('Prejuízo da reparação'),
            shape: const Border(),
            childrenPadding: const EdgeInsets.only(bottom: 8),
            expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ...costRows(cost),
              AmountRow('Prejuízo', PtFormat.money(cost.total), isStrong: true),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(TechStrings.lossBreakdown(cost)),
              ),
            ],
          ),
      ],
    );
  }
}

/// What a work order cost, line by line.
List<Widget> costRows(WorkOrderCost cost) => [
  if (cost.parts.isPositive) AmountRow('Custo das peças', PtFormat.money(cost.parts)),
  if (cost.shipping.isPositive) AmountRow('Custo dos portes', PtFormat.money(cost.shipping)),
  if (cost.returnShipping.isPositive) AmountRow('Portes das devoluções', PtFormat.money(cost.returnShipping)),
  if (cost.refunds.isPositive) AmountRow('Reembolsos do fornecedor', '− ${PtFormat.money(cost.refunds)}'),
];

class _ShipmentTile extends ConsumerWidget {
  const _ShipmentTile(this.order, this.number, this.shipment, this.parts);

  final Doc<TechWorkOrder> order;
  final String number;
  final TechReturnShipment shipment;
  final List<Doc<TechPart>> parts;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final TechReturnShipment(
      :supplierName,
      :partIds,
      :sentOn,
      :trackingNumber,
      :shippingCents,
      :refund,
      :refundCents,
      :refundedOn,
    ) = shipment;
    // Listened to from here, so that a correction already knows what Finance did.
    final events = ref.watch(bridgeEventsProvider(order.id)).value;
    BridgeEventStatus? told(String eventId) => events?.find(eventId)?.value.status;
    final isExpected = refund == TechRefundState.expected;
    final link = SupplierRules.link(trackingNumber);
    final names = [
      for (final part in parts)
        if (partIds.contains(part.id)) TechStrings.partName(part.value),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          leading: const Icon(Icons.assignment_return_outlined),
          title: Text(names.join(', ')),
          subtitle: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: [
                    ['Devolvida a ${PtFormat.date(sentOn)}', ?supplierName].join(' · '),
                    if (trackingNumber != null && link == null) 'Tracking $trackingNumber',
                    if (shippingCents.isPositive)
                      [
                        'Portes ${PtFormat.money(shippingCents)}',
                        ?TechStrings.bridgeStatuses[told(shipment.shippingEventId)],
                      ].join(' · '),
                    '',
                  ].join('\n'),
                ),
                TextSpan(
                  text: switch (refund) {
                    TechRefundState.expected => 'Reembolso por receber: ${PtFormat.money(refundCents)}',
                    TechRefundState.received => [
                      'Reembolso de ${PtFormat.money(refundCents)} recebido a ${PtFormat.date(refundedOn!)}',
                      ?TechStrings.bridgeStatuses[told(shipment.refundEventId)],
                    ].join(' · '),
                    TechRefundState.none => 'Sem reembolso',
                  },
                  style: isExpected ? const TextStyle(fontWeight: FontWeight.w600) : null,
                ),
              ],
            ),
          ),
          trailing: PopupMenuButton<void>(
            tooltip: 'Opções da devolução',
            itemBuilder: (_) => [
              PopupMenuItem(
                onTap: () => correctShipment(context, ref, order.id, number, shipment),
                child: const Text('Corrigir devolução'),
              ),
              if (isExpected)
                PopupMenuItem(
                  onTap: () => setRefund(context, ref, order.id, number, shipment, TechRefundState.none),
                  child: const Text('Não vai haver reembolso'),
                )
              else ...[
                if (refund == TechRefundState.received)
                  PopupMenuItem(
                    onTap: () => receiveRefund(context, ref, order.id, number, shipment),
                    child: const Text('Corrigir reembolso'),
                  ),
                PopupMenuItem(
                  onTap: () => setRefund(context, ref, order.id, number, shipment, TechRefundState.expected),
                  child: Text(refund == TechRefundState.received ? 'Afinal não recebi' : 'Afinal vai haver reembolso'),
                ),
              ],
              if (refund != TechRefundState.received)
                PopupMenuItem(
                  onTap: () => annulShipment(context, ref, order.id, number, shipment),
                  child: const Text('Anular devolução'),
                ),
            ],
          ),
        ),
        if (isExpected || trackingNumber != null)
          Padding(
            // Aligned with the text of the tile.
            padding: const EdgeInsetsDirectional.fromSTEB(56, 0, 16, 8),
            child: Wrap(
              spacing: 8,
              children: [
                if (isExpected)
                  FilledButton.tonal(
                    onPressed: () => receiveRefund(context, ref, order.id, number, shipment),
                    child: const Text('Recebido'),
                  ),
                if (link != null)
                  TextButton(onPressed: () => openOutside(context, link), child: const Text('Seguir devolução'))
                else if (trackingNumber != null)
                  TextButton(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: trackingNumber));
                      if (context.mounted) showMessage(context, 'Tracking copiado');
                    },
                    child: const Text('Copiar tracking'),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
