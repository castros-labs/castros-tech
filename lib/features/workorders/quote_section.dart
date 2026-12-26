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

/// The quote of a work order.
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
    // The first quote already is the next step of a diagnosis, at the top of the page.
    final canIssue =
        QuoteRules.canIssue(order.value) && (quote != null || order.value.status != TechWorkOrderStatus.diagnosing);
    if (quote == null && !canIssue) return const SizedBox.shrink();
    final isPending = QuoteRules.isPending(order.value);
    final phone = ref.watch(clientsProvider).value?.find(order.value.clientId)?.value.phoneE164;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Orçamento'),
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
