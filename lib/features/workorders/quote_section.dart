import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/routes.dart';
import '../../app/strings.dart';
import '../../app/widgets/contact_buttons.dart';
import '../../app/widgets/quote_views.dart';
import '../../app/widgets/section_title.dart';
import '../../domain/workorders/quote_rules.dart';
import 'status_flow.dart';

/// The quote of a work order and, once approved, its parts.
class QuoteSection extends ConsumerWidget {
  const QuoteSection(this.order, {super.key});

  final Doc<TechWorkOrder> order;

  static String _dates(TechQuote quote) => [
    'Enviado a ${PtFormat.date(quote.sentOn)} · ${TechStrings.quoteChannels[quote.channel]}',
    if (quote.approvedOn case final on?) 'Aprovado a ${PtFormat.date(on)}',
  ].join('\n');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final TechWorkOrder(:quote, :quoteInternal, :quoteDraft, :previousQuote) = order.value;
    final parts = [...QuoteRules.current(ref.watch(partsProvider(order.id)).value?.docs ?? const [])];
    // The first quote already is the next step of a diagnosis, at the top of the page.
    final canIssue =
        QuoteRules.canIssue(order.value) && (quote != null || order.value.status != TechWorkOrderStatus.diagnosing);
    if (quote == null && !canIssue && parts.isEmpty) return const SizedBox.shrink();
    final isPending = QuoteRules.isPending(order.value);
    final phone = ref.watch(clientsProvider).value?.find(order.value.clientId)?.value.phoneE164;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Orçamento e peças'),
        if (quote != null) ...[
          ClientQuoteView(quote),
          Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 8), child: Text(_dates(quote))),
        ],
        if (previousQuote != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              'O cliente tinha aprovado ${TechStrings.euros(previousQuote.quote.totalCents)}. '
              'Esse orçamento mantém-se se recusar o novo.',
            ),
          ),
        if (quote != null && quoteInternal != null)
          InternalQuoteView(
            internal: quoteInternal,
            clientParts: Money.sum(quote.lines.map((line) => line.clientUnitCents * line.quantity)),
            pricing: ref.watch(pricingProvider),
          ),
        for (final part in parts) _PartTile(order, part),
        if (canIssue)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () => context.push(Routes.quote(order.id)),
                  icon: const Icon(Icons.request_quote_outlined),
                  label: Text(
                    quoteDraft != null
                        ? 'Continuar orçamento'
                        : isPending
                        ? 'Mudar orçamento'
                        : quote != null
                        ? 'Novo orçamento'
                        : 'Emitir orçamento',
                  ),
                ),
                if (isPending && phone != null)
                  OutlinedButton.icon(
                    onPressed: () => openWhatsApp(context, phone, text: TechStrings.quoteMessage(order.value, quote!)),
                    icon: const Icon(Icons.chat_outlined),
                    label: const Text('Enviar outra vez'),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _PartTile extends ConsumerWidget {
  const _PartTile(this.order, this.part);

  final Doc<TechWorkOrder> order;
  final Doc<TechPart> part;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final TechPart(:description, :quantity, :receivedOn, :isDropped) = part.value;
    final isMissing = QuoteRules.isMissing(part.value);
    final isDone = order.value.deliveredOn != null || order.value.closure != null;
    return ListTile(
      leading: Icon(isMissing ? Icons.shopping_cart_outlined : Icons.inventory_2_outlined),
      title: Text(quantity == 1 ? description : '$quantity × $description'),
      subtitle: Text(
        [
          if (receivedOn != null) 'Cá desde ${PtFormat.date(receivedOn)}' else 'Por comprar',
          if (isDropped ?? false) 'Ficou fora do orçamento: não é cobrada',
        ].join('\n'),
      ),
      trailing: isDone
          ? null
          : TextButton(
              onPressed: () => receivePart(context, ref, order, part.id, isHere: isMissing),
              child: Text(isMissing ? 'Chegou' : 'Não chegou'),
            ),
    );
  }
}
