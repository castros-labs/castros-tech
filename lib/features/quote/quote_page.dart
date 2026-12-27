import 'dart:async';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/strings.dart';
import '../../app/widgets/contact_buttons.dart';
import '../../app/widgets/feedback.dart';
import '../../app/widgets/missing_page.dart';
import '../../app/widgets/quote_views.dart';
import '../../app/widgets/section_title.dart';
import '../../app/widgets/work_order_undo.dart';
import '../../domain/parts/part_rules.dart';
import '../../domain/price_book/price_book_rules.dart';
import '../../domain/pricing/pricing.dart';
import '../../domain/refusal.dart';
import '../../domain/workorders/quote_rules.dart';
import '../../domain/workorders/work_order_rules.dart';
import 'line_page.dart';
import 'review_page.dart';

/// Quote window of a work order (RF-TECH-12, 24, 62…66, 69).
class QuotePage extends ConsumerWidget {
  const QuotePage(this.id, {super.key});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) => AsyncDocs(
    value: ref.watch(workOrdersProvider),
    builder: (context, orders) {
      final order = orders.find(id);
      if (order == null) return const MissingPage('Esta reparação já não existe.');
      // The prices of the shops come from it, so it is waited for.
      return AsyncDocs(
        value: ref.watch(priceBookProvider),
        builder: (context, book) => _QuoteForm(order: order, book: book),
      );
    },
  );
}

class _QuoteForm extends ConsumerStatefulWidget {
  const _QuoteForm({required this.order, required this.book});

  final Doc<TechWorkOrder> order;
  final DocList<TechPriceBookEntry> book;

  @override
  ConsumerState<_QuoteForm> createState() => _QuoteFormState();
}

class _QuoteFormState extends ConsumerState<_QuoteForm> {
  static const _empty = TechQuoteInput(lines: [], shippingCostCents: Money.zero);

  final _form = GlobalKey<FormState>();
  late final AppLifecycleListener _lifecycle;

  /// What the window opened with: the draft, or the last quote sent.
  late final TechQuoteInput _initial;
  late List<TechQuoteLineInput> _lines;
  late Money _shipping;
  late Money? _labor;
  late Money? _typedTotal;
  late bool _isTyped;

  /// The totals start again from zero when the quote is cleared.
  int _version = 0;
  bool _isSent = false;

  /// After a refused try, an error leaves as soon as it is corrected.
  bool _wasRefused = false;

  TechWorkOrder get _order => widget.order.value;

  /// A typed total that is not valid yet is not kept.
  TechQuoteInput get _input {
    final total = _isTyped ? _typedTotal : null;
    return TechQuoteInput(
      lines: _lines,
      shippingCostCents: _shipping,
      laborCents: _labor,
      totalCents: total != null && Pricing(ref.read(pricingProvider)).isValidTotal(total) ? total : null,
    );
  }

  @override
  void initState() {
    super.initState();
    final stored = _order.quoteDraft ?? _order.quoteInternal?.input ?? _empty;
    _initial = stored.copyWith(lines: [for (final line in stored.lines) _withNewerPrices(_withRealCost(line))]);
    _start(_initial);
    // Also when Android closes the app in the background.
    _lifecycle = AppLifecycleListener(onHide: _keepDraft);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _start(TechQuoteInput input) {
    _lines = [...input.lines];
    _shipping = input.shippingCostCents;
    _labor = input.laborCents;
    _typedTotal = input.totalCents;
    _isTyped = input.totalCents != null;
    _version++;
  }

  /// Bought for an earlier quote, by id of the line.
  TechPart? _purchased(String id) {
    final part = ref.read(partsProvider(widget.order.id)).value?.find(id)?.value;
    return part != null && part.deletedAt == null && PartRules.isBought(part) ? part : null;
  }

  /// Already taken from the stock, by id of the line.
  TechPart? _taken(String id) {
    final part = ref.read(partsProvider(widget.order.id)).value?.find(id)?.value;
    return part != null && part.deletedAt == null && PartRules.isFromStock(part) ? part : null;
  }

  /// The part may have been bought or taken from the stock after the quote.
  TechQuoteLineInput _withRealCost(TechQuoteLineInput line) {
    if (_purchased(line.id) case final bought?) {
      return line.copyWith(unitCostCents: bought.unitCostCents, stockItemId: null);
    }
    // A draft already has what the owner chose after that.
    if (_order.quoteDraft != null || !QuoteRules.isApproved(_order)) return line;
    return switch (_taken(line.id)) {
      final taken? => line.copyWith(
        unitCostCents: taken.unitCostCents,
        stockItemId: taken.stockItemId,
        isInHand: false,
      ),
      null => line.copyWith(stockItemId: null),
    };
  }

  TechQuoteLineInput _withNewerPrices(TechQuoteLineInput line) {
    final key = PriceBookRules.partKey(_order.deviceSnapshot.category, line.model, line.partType, line.description);
    final known = widget.book.find(PriceBookRules.entryId(key))?.value.competitors ?? const {};
    return line.copyWith(
      competitors: {
        ...line.competitors,
        for (final MapEntry(key: shop, value: price) in known.entries)
          if (!(line.competitors[shop]?.observedOn.isAfter(price.observedOn) ?? false)) shop: price,
      },
    );
  }

  void _keepDraft() {
    final input = _input;
    if (_isSent || input == _initial) return;
    // The work order as it is now, not as it was when the window opened.
    final current = ref.read(workOrdersProvider).value?.find(widget.order.id);
    if (current == null) return;
    ref.read(quoteActionsProvider).saveDraft(current, input == _empty ? null : input);
  }

  Future<void> _editLine([TechQuoteLineInput? line]) async {
    final edited = await Navigator.of(context).push(
      MaterialPageRoute<LineResult>(
        fullscreenDialog: line == null,
        builder: (context) => LinePage(
          line: line,
          newId: ref.read(quoteActionsProvider).newLineId(),
          others: [..._lines.where((other) => other.id != line?.id)],
          device: _order.deviceSnapshot,
          purchased: line == null ? null : _purchased(line.id),
          taken: line == null ? null : _taken(line.id),
        ),
      ),
    );
    if (edited == null || !mounted) return;
    setState(() {
      switch (edited) {
        case LineSaved(line: final saved):
          final at = _lines.indexWhere((other) => other.id == saved.id);
          at < 0 ? _lines.add(saved) : _lines[at] = saved;
        case LineRemoved():
          _lines.removeWhere((other) => other.id == line!.id);
      }
      // A host that left, or became a gift itself, is chosen again.
      final hosts = {
        for (final line in _lines)
          if (!line.isGift) line.id,
      };
      _lines = [for (final line in _lines) hosts.contains(line.giftHostId) ? line : line.copyWith(giftHostId: null)];
    });
  }

  Future<void> _review(PricedQuote priced) async {
    if (!_form.currentState!.validate()) {
      setState(() => _wasRefused = true);
      return;
    }
    final parts = ref.read(partsProvider(widget.order.id)).value?.docs ?? const [];
    final kept = {for (final line in _lines) line.id};
    final phone = ref.read(clientsProvider).value?.find(_order.clientId)?.value.phoneE164;
    final answer = await Navigator.of(context).push(
      MaterialPageRoute<ReviewResult>(
        builder: (context) => ReviewPage(
          quote: priced.toQuote(sentOn: today(), channel: TechQuoteChannel.inPerson),
          hasPhone: phone != null,
          needsReason: QuoteRules.isApproved(_order),
          leftOut: [
            for (final part in PartRules.current(parts))
              if (part.value.state != TechPartState.planned &&
                  !PartRules.isExtra(part.value) &&
                  !kept.contains(part.id))
                part.value.description,
          ],
        ),
      ),
    );
    if (answer == null || !mounted) return;
    late final WorkOrderOutcome outcome;
    late final Doc<TechWorkOrder> before;
    final sent = await attempt(context, () async {
      final current = ref.read(workOrdersProvider).value?.find(widget.order.id);
      // Another device changed the quote or the state while this window was open.
      if (current == null || current.value.quote != _order.quote || !QuoteRules.canIssue(current.value)) {
        throw const RefusedException(Refusal.workOrderChanged);
      }
      before = current;
      outcome = ref
          .read(quoteActionsProvider)
          .send(current, priced, answer.channel, reason: answer.reason, book: ref.read(priceBookProvider).value);
    });
    if (!sent || !mounted) return;
    _isSent = true;
    if (before.value.status != outcome.order.status) {
      offerUndo(context, before.id, before: before.value, outcome: outcome);
    } else {
      showMessage(context, 'Orçamento gravado');
    }
    if (answer.channel == TechQuoteChannel.whatsapp) {
      unawaited(openWhatsApp(context, phone!, text: TechStrings.quoteMessage(_order, outcome.order.quote!)));
    }
    context.pop();
  }

  Future<void> _clear() async {
    final confirmed = await confirm(
      context,
      title: 'Começar de novo?',
      body: 'As peças e os valores desta janela são apagados. O que já foi enviado ao cliente fica.',
      action: 'Começar de novo',
    );
    if (confirmed && mounted) setState(() => _start(_empty));
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(pricingProvider);
    // Known by the time a part is chosen from it.
    ref.listen(stockProvider, (_, _) {});
    final arrived = {
      for (final part in PartRules.current(ref.watch(partsProvider(widget.order.id)).value?.docs ?? const []))
        if (!PartRules.isPlanned(part.value)) part.id: part.value.state,
    };
    if (!QuoteRules.canIssue(_order)) return const MissingPage('Esta reparação já não aceita um orçamento.');
    final pricing = Pricing(settings);
    final priced = pricing.price(_input);
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _keepDraft();
      },
      child: FormScaffold(
        title: 'Orçamento ${WorkOrderRules.number(_order)}',
        actions: [
          PopupMenuButton<void>(
            itemBuilder: (context) => [
              PopupMenuItem(onTap: () => unawaited(_clear()), child: const Text('Começar de novo')),
            ],
          ),
        ],
        action: 'Rever e enviar',
        onAction: () => unawaited(_review(priced)),
        child: Form(
          key: _form,
          autovalidateMode: _wasRefused ? AutovalidateMode.onUserInteraction : AutovalidateMode.disabled,
          child: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              const SectionTitle('Peças'),
              if (_lines.isEmpty)
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: Text('Sem peças: o orçamento é só mão de obra.'),
                ),
              for (final line in priced.lines)
                _LineTile(
                  line,
                  settings,
                  state:
                      arrived[line.input.id] ?? (line.input.isInHand ? TechPartState.received : TechPartState.planned),
                  onTap: () => unawaited(_editLine(line.input)),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: OutlinedButton.icon(
                    onPressed: _lines.length < 30 ? () => unawaited(_editLine()) : null,
                    icon: const Icon(Icons.add),
                    label: const Text('Adicionar peça'),
                  ),
                ),
              ),
              const SectionTitle('Valores'),
              Padding(
                key: ValueKey(_version),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Column(
                  children: [
                    EuroField(
                      label: 'Mão de obra de partida',
                      helperText: 'Se ficar vazio: ${TechStrings.euros(settings.defaultLaborCents)}',
                      initialValue: _labor,
                      isRequired: false,
                      onChanged: (labor) => setState(() => _labor = labor),
                    ),
                    const SizedBox(height: 12),
                    EuroField(
                      label: 'Custo dos portes (opcional)',
                      initialValue: _shipping.isZero ? null : _shipping,
                      isRequired: false,
                      onChanged: (shipping) => setState(() => _shipping = shipping ?? Money.zero),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Escrever o total'),
                      subtitle: const Text('Sem ajuste automático'),
                      value: _isTyped,
                      onChanged: (isTyped) => setState(() => _isTyped = isTyped),
                    ),
                    if (_isTyped)
                      EuroField(
                        label: 'Total',
                        helperText: 'Múltiplo de 5 €',
                        initialValue: _typedTotal,
                        autofocus: _typedTotal == null,
                        onChanged: (total) => setState(() => _typedTotal = total),
                        validator: (total) => pricing.isValidTotal(total) ? null : TechStrings.totalNotMultipleOf5,
                      ),
                  ],
                ),
              ),
              const SectionTitle('Para o cliente'),
              ClientQuoteView(priced.toQuote(sentOn: today(), channel: TechQuoteChannel.inPerson)),
              for (final warning in priced.warnings) ?_warning(context, warning, priced, settings),
              InternalQuoteView(
                internal: priced.toInternal(),
                clientParts: priced.partsClient,
                pricing: settings,
                perShop: priced.perShop,
                explanation: _explanation(priced),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Widget? _warning(BuildContext context, TechQuoteWarning warning, PricedQuote priced, TechPricing settings) {
    final text = switch (warning) {
      TechQuoteWarning.belowMinProfit => 'Lucro abaixo de ${TechStrings.euros(settings.minProfitCents)}',
      TechQuoteWarning.negativeLabor => 'Mão de obra negativa: o total fica abaixo das peças',
      TechQuoteWarning.aboveCompetitor => 'Preço acima da concorrência',
      TechQuoteWarning.referenceMissing => 'Sem referência completa: faltam preços das lojas',
    };
    final scheme = Theme.of(context).colorScheme;
    final isMild = warning == TechQuoteWarning.referenceMissing;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Row(
        children: [
          Icon(isMild ? Icons.info_outline : Icons.warning_amber, color: isMild ? scheme.outline : scheme.error),
          const SizedBox(width: 12),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }

  /// Why the total is not simply the sum.
  static String? _explanation(PricedQuote priced) {
    final last = priced.adjustments.lastOrNull;
    final from = priced.roundedTotal;
    final comparison = priced.comparison;
    if (last == null || from == null || comparison == null) return null;
    final (a, b) = (TechStrings.euros(from), TechStrings.euros(priced.total));
    final target = comparison.targetCents;
    final ceiling = comparison.ceilingCents;
    return switch (last.reason) {
      TechQuoteStepReason.belowTarget => 'Total de $a para $b, para chegar ao alvo de ${PtFormat.money(target!)}.',
      TechQuoteStepReason.aboveTarget => 'Total de $a para $b: estava acima do teto de ${PtFormat.money(ceiling!)}.',
      TechQuoteStepReason.plus5WouldExceedCeiling =>
        'Fica em $b, abaixo do alvo de ${PtFormat.money(target!)}: mais 5 € passaria o teto de ${PtFormat.money(ceiling!)}.',
      TechQuoteStepReason.minProfitFloor =>
        'Fica em $b: −5 € deixaria um lucro de ${PtFormat.money(priced.profit - const Money(500))}, abaixo do mínimo.',
      TechQuoteStepReason.betweenTargetAndCeiling || null => null,
    };
  }
}

class _LineTile extends StatelessWidget {
  const _LineTile(this.line, this.pricing, {required this.state, required this.onTap});

  final PricedLine line;
  final TechPricing pricing;

  /// Not planned: the owner had it, or it was bought for an earlier quote.
  final TechPartState state;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final input = line.input;
    final toAsk = input.comparable && !input.isGift
        ? PriceBookRules.shopsToAsk(input.competitors, today(), pricing)
        : const <TechReferenceShop>[];
    final price = input.isGift
        ? 'Oferta · ${TechStrings.euros(Money.zero)}'
        : TechStrings.euros(line.clientUnit * input.quantity);
    return ListTile(
      title: Text(input.quantity == 1 ? input.description : '${input.quantity} × ${input.description}'),
      subtitle: Text(
        [
          price,
          switch (state) {
            TechPartState.planned when input.stockItemId == null => 'Por comprar',
            TechPartState.ordered => 'Já encomendada',
            _ when input.stockItemId != null => 'Do stock',
            _ => 'Já a tenho',
          },
          for (final shop in toAsk)
            input.competitors[shop.id] == null ? 'Falta o preço da ${shop.name}' : '${shop.name}: preço desatualizado',
        ].join('\n'),
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}
