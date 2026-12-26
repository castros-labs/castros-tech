import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/strings.dart';
import '../../app/widgets/contact_buttons.dart';
import '../../app/widgets/quote_views.dart';
import '../../app/widgets/section_title.dart';
import '../../domain/parts/part_rules.dart';
import '../../domain/payments/payment_rules.dart';
import '../../domain/workorders/work_order_rules.dart';
import 'payment_flow.dart';

/// What the client paid and still owes (RF-TECH-25…28, 55).
class PaymentSection extends ConsumerWidget {
  const PaymentSection(this.order, {super.key});

  final Doc<TechWorkOrder> order;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final payments = order.value.payments ?? const {};
    final isClosed = order.value.status == WoStatus.closed;
    // Cancelled without any money: there is nothing to say.
    if (isClosed && payments.isEmpty) return const SizedBox.shrink();
    final (:status, :paid, deposit: _, :due) = PaymentRules.summary(order.value);
    final events = payments.isEmpty ? null : ref.watch(bridgeEventsProvider(order.id)).value;
    final isWarning = status == TechPaymentStatus.depositToRefund || PaymentRules.isOverdue(order.value);
    final phone = ref.watch(clientsProvider).value?.find(order.value.clientId)?.value.phoneE164;
    final canRecord = !isClosed || paid.isPositive;
    // Added up from the parts: the sums in the work order can be behind.
    final parts = ref.watch(partsProvider(order.id)).value;
    final costed = parts == null ? order.value : PartRules.withCosts(order.value, parts.docs.map((part) => part.value));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Pagamentos'),
        if (payments.isNotEmpty || due != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            // Read on its own, and not as part of the first payment.
            child: Semantics(
              container: true,
              child: Text(
                due == null && status == TechPaymentStatus.partial
                    ? 'Sinal recebido'
                    : TechStrings.paymentStatuses[status]!,
                style: Theme.of(context).textTheme.bodyLarge
                    ?.copyWith(color: isWarning ? Theme.of(context).colorScheme.error : null),
              ),
            ),
          ),
        if (paid.isNegative)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Text('Devolveu ${PtFormat.money(-paid)} a mais do que recebeu. Confirme os reembolsos.'),
          ),
        if (due != null && due.isPositive) AmountRow('Falta receber', PtFormat.money(due), isStrong: true),
        if (status == TechPaymentStatus.depositToRefund)
          AmountRow('A devolver', PtFormat.money(paid), isStrong: true)
        else if (payments.isNotEmpty)
          AmountRow('Recebido', PtFormat.money(paid)),
        for (final id in payments.keys.toList()..sort())
          // One element of the screen reader each, with its own place.
          Semantics(
            container: true,
            child: _PaymentTile(order, id, payments[id]!, events?.find(payments[id]!.eventId)?.value),
          ),
        if (order.value.deliveredOn != null)
          if (PaymentRules.profit(costed) case final profit?)
            ExpansionTile(
              leading: const Icon(Icons.visibility_off_outlined),
              title: const Text('Só para si'),
              subtitle: const Text('Lucro da reparação'),
              shape: const Border(),
              childrenPadding: const EdgeInsets.only(bottom: 8),
              expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AmountRow('Valor final', PtFormat.money(order.value.finalPriceCents!)),
                if (costed.partsCostCents.isPositive)
                  AmountRow('Custo das peças', PtFormat.money(costed.partsCostCents)),
                if (costed.shippingCostCents.isPositive)
                  AmountRow('Custo dos portes', PtFormat.money(costed.shippingCostCents)),
                AmountRow('Lucro', PtFormat.money(profit), isStrong: true),
              ],
            ),
        if (canRecord)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () => recordPayment(context, ref, order.id, order.value),
                  icon: const Icon(Icons.payments_outlined),
                  label: Text(
                    isClosed
                        ? 'Registar reembolso'
                        : PaymentRules.takesDeposit(order.value)
                        ? 'Registar sinal'
                        : 'Registar pagamento',
                  ),
                ),
                if (phone != null && PaymentRules.isOverdue(order.value))
                  OutlinedButton.icon(
                    onPressed: () => openWhatsApp(context, phone, text: TechStrings.reminderMessage(order.value, due!)),
                    icon: const Icon(Icons.chat_outlined),
                    label: const Text('Lembrar pagamento'),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _PaymentTile extends ConsumerWidget {
  const _PaymentTile(this.order, this.id, this.payment, this.event);

  final Doc<TechWorkOrder> order;
  final String id;
  final TechPayment payment;
  final BridgeEvent? event;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final TechPayment(:kind, :amountCents, :method, :receivedOn, :annulledAt) = payment;
    final isAnnulled = annulledAt != null;
    return ListTile(
      leading: Icon(kind == TechPaymentKind.refund ? Icons.north_east : Icons.south_west),
      title: Text(
        '${TechStrings.paymentKinds[kind]} · ${PtFormat.money(amountCents)}',
        style: isAnnulled ? const TextStyle(decoration: TextDecoration.lineThrough) : null,
      ),
      subtitle: Text(
        [
          '${PtFormat.date(receivedOn)} · ${TechStrings.paymentMethods[method]}',
          if (isAnnulled) 'Anulado' else ?TechStrings.bridgeStatuses[event?.status],
        ].join('\n'),
      ),
      trailing: isAnnulled ? null : const Icon(Icons.chevron_right),
      onTap: isAnnulled ? null : () => changePayment(context, ref, order, id),
    );
  }
}
