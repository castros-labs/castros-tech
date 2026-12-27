import 'dart:async';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/routes.dart';
import '../../app/strings.dart';
import '../../app/widgets/feedback.dart';
import '../../app/widgets/missing_page.dart';
import '../../app/widgets/quote_views.dart';
import '../../app/widgets/invoices.dart';
import '../../app/widgets/section_title.dart';
import '../../domain/bridge/bridge_rules.dart';
import '../../domain/files/invoice_rules.dart';
import '../../domain/stock/stock_rules.dart';
import '../../domain/workorders/work_order_rules.dart';

/// An item of the stock: how many, what they cost and every movement (RF-TECH-20, 22).
class StockItemPage extends ConsumerStatefulWidget {
  const StockItemPage(this.id, {super.key});

  final String id;

  @override
  ConsumerState<StockItemPage> createState() => _StockItemPageState();
}

class _StockItemPageState extends ConsumerState<StockItemPage> {
  /// Something is being done on the server.
  bool _isBusy = false;

  Future<void> _onServer(Future<void> Function() change, String done) async {
    setState(() => _isBusy = true);
    final succeeded = await attempt(context, change);
    if (!mounted) return;
    setState(() => _isBusy = false);
    if (succeeded) showMessage(context, done);
  }

  Future<void> _adjust(Doc<TechStockItem> item) async {
    final answer = await showDialog<({int counted, String reason})>(
      context: context,
      builder: (context) => _CountDialog(item.value.quantityOnHand),
    );
    if (answer == null || !mounted) return;
    await attempt(
      context,
      () async => ref
          .read(stockActionsProvider)
          .adjust(ref.read(stockProvider).value, item.id, answer.counted, reason: answer.reason),
    );
  }

  Future<void> _setThreshold(Doc<TechStockItem> item) async {
    final answer = await showDialog<({int? threshold})>(
      context: context,
      builder: (context) => _ThresholdDialog(item.value.lowStockThreshold),
    );
    if (answer != null) ref.read(stockActionsProvider).setThreshold(item, answer.threshold);
  }

  static Purchase _purchase(Doc<TechStockMovement> lot) => Purchase.lot(lot.value.itemId, lot.id, lot.value.movedOn);

  Future<void> _annul(Doc<TechStockMovement> lot, {required int invoices}) async {
    final accepted = await confirm(
      context,
      title: 'Anular esta entrada?',
      body: [
        'Saem ${TechStrings.units(lot.value.quantity)} do stock e o custo médio é refeito.',
        if (BridgeRules.isLotTold(lot.value)) 'Se a Finance já confirmou a compra, recebe um estorno para confirmar.',
        if (invoices > 0) 'A fatura vai para o lixo do Google Drive.',
      ].join(' '),
      action: 'Anular',
    );
    if (accepted && mounted) {
      final files = ref.read(invoicesProvider);
      await _onServer(() async {
        await ref.read(stockActionsProvider).annulLot(lot);
        files.removeAllOf(_purchase(lot));
      }, 'Entrada anulada');
    }
  }

  @override
  Widget build(BuildContext context) => AsyncDocs(
    value: ref.watch(stockProvider),
    builder: (context, items) {
      final item = items.find(widget.id);
      if (item == null) return const MissingPage('Esta peça já não está no stock.');
      final TechStockItem(:quantityOnHand, :avgUnitCostCents, :lowStockThreshold) = item.value;
      final expensed = StockRules.expensed(item.value);
      final isArchived = StockRules.isArchived(item.value);
      return Scaffold(
        appBar: AppBar(
          title: Text(item.value.description),
          actions: [
            if (item.pending) const PendingIcon(),
            PopupMenuButton<void>(
              enabled: !_isBusy,
              itemBuilder: (_) => [
                PopupMenuItem(onTap: () => unawaited(_setThreshold(item)), child: const Text('Aviso de stock baixo')),
                PopupMenuItem(
                  onTap: () => unawaited(
                    _onServer(() => ref.read(stockActionsProvider).recalculate(item.id), 'Totais refeitos'),
                  ),
                  child: const Text('Recalcular'),
                ),
                PopupMenuItem(
                  onTap: () => ref.read(stockActionsProvider).setArchived(item, isArchived: !isArchived),
                  child: Text(isArchived ? 'Tirar do arquivo' : 'Arquivar'),
                ),
              ],
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            if (_isBusy) const LinearProgressIndicator(),
            ListTile(
              title: Text(item.value.model ?? 'Serve em vários modelos'),
              subtitle: Text(
                [
                  '${TechStrings.categories[item.value.category]} · ${TechStrings.partTypes[item.value.partType]}',
                  if (isArchived) 'Arquivada',
                ].join('\n'),
              ),
            ),
            AmountRow('Em stock', TechStrings.units(quantityOnHand), isStrong: true),
            if (quantityOnHand < 0 || StockRules.isLow(item.value))
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                child: Text(
                  quantityOnHand < 0
                      ? 'Saiu mais do que tinha. Conte as que tem e acerte a quantidade.'
                      : 'Stock baixo',
                  style: TextStyle(color: Theme.of(context).colorScheme.error, fontWeight: FontWeight.w600),
                ),
              ),
            AmountRow('Custo médio', PtFormat.money(avgUnitCostCents)),
            AmountRow('Valor', PtFormat.money(StockRules.value(item.value))),
            if (lowStockThreshold != null) AmountRow('Aviso de stock baixo', 'com $lowStockThreshold ou menos'),
            if (expensed > 0)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                child: Text(
                  '${TechStrings.units(expensed)} de reparações canceladas, onde o custo já contou: '
                  '${expensed == 1 ? 'é a primeira a sair' : 'são as primeiras a sair'} e não '
                  '${expensed == 1 ? 'volta' : 'voltam'} a contar.',
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: _isBusy ? null : () => context.push(Routes.newLot(itemId: item.id)),
                    icon: const Icon(Icons.add),
                    label: const Text('Entrada'),
                  ),
                  OutlinedButton(
                    onPressed: _isBusy ? null : () => unawaited(_adjust(item)),
                    child: const Text('Acertar quantidade'),
                  ),
                ],
              ),
            ),
            const SectionTitle('Movimentos'),
            AsyncDocs(
              value: ref.watch(movementsProvider(item.id)),
              builder: (context, movements) {
                final undone = {for (final movement in movements.docs) ?movement.value.undoes};
                final stored = ref.watch(invoicesOfProvider((of: InvoiceOf.stockItem, id: item.id))).value?.docs;
                int invoices(String id) => stored?.where((invoice) => invoice.value.movementId == id).length ?? 0;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    InvalidNotice(movements.invalid),
                    for (final movement in movements.docs)
                      _MovementTile(
                        movement,
                        isUndone: undone.contains(movement.id),
                        invoices: invoices(movement.id),
                        onInvoices: () => unawaited(
                          openInvoices(context, _purchase(movement), name: TechStrings.stockItem(item.value)),
                        ),
                        onAnnul: _isBusy ? null : () => unawaited(_annul(movement, invoices: invoices(movement.id))),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      );
    },
  );
}

class _MovementTile extends ConsumerWidget {
  const _MovementTile(
    this.movement, {
    required this.isUndone,
    required this.invoices,
    required this.onInvoices,
    required this.onAnnul,
  });

  final Doc<TechStockMovement> movement;
  final bool isUndone;

  /// How many it has, when it is a lot.
  final int invoices;
  final VoidCallback onInvoices;
  final VoidCallback? onAnnul;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final TechStockMovement(
      :kind,
      :quantity,
      :unitCostCents,
      :totalCents,
      :supplierName,
      :movedOn,
      :woId,
      :undoes,
      :note,
    ) = movement.value;
    final order = woId == null ? null : ref.watch(workOrdersProvider).value?.find(woId)?.value;
    // "da WO-0042", or "de uma reparação" when it is not on this phone.
    String place(String contracted, String plain) =>
        order == null ? '$plain uma reparação' : '$contracted ${WorkOrderRules.number(order)}';
    final isLot = StockRules.isLot(movement.value);
    final hasMenu = isLot && !isUndone;
    return ListTile(
      leading: Icon(switch (kind) {
        TechStockMovementKind.stockIn => Icons.south_west,
        TechStockMovementKind.stockOut => Icons.north_east,
        TechStockMovementKind.adjust => Icons.tune,
      }),
      title: Text(
        [
          quantity > 0 ? '+$quantity' : '−${-quantity}',
          if (isLot)
            'Entrada'
          else if (kind == TechStockMovementKind.adjust)
            'Acerto'
          else if (woId == null)
            'Entrada anulada'
          else
            switch ((quantity > 0, undoes != null)) {
              (true, true) => 'Voltou ${place('da', 'de')}',
              (true, false) => 'Guardada ${place('da', 'de')}',
              (false, true) => 'Voltou ${place('à', 'a')}',
              (false, false) => 'Usada ${place('na', 'em')}',
            },
        ].join(' · '),
        style: isUndone && isLot ? const TextStyle(decoration: TextDecoration.lineThrough) : null,
      ),
      subtitle: Text(
        [
          [PtFormat.date(movedOn), ?supplierName].join(' · '),
          if (isLot && totalCents != null)
            '${PtFormat.money(totalCents)} no total, ${PtFormat.money(unitCostCents)} cada uma',
          if (isLot && isUndone) 'Anulada' else if (invoices > 0) 'Com ${TechStrings.invoices(invoices)}',
          ?note,
        ].join('\n'),
      ),
      trailing: hasMenu
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (movement.pending) const PendingIcon(),
                PopupMenuButton<void>(
                  tooltip: 'Opções da entrada',
                  itemBuilder: (_) => [
                    PopupMenuItem(onTap: onInvoices, child: Text(invoices == 0 ? 'Juntar fatura' : 'Faturas')),
                    if (!movement.pending)
                      PopupMenuItem(enabled: onAnnul != null, onTap: onAnnul, child: const Text('Anular entrada')),
                  ],
                ),
              ],
            )
          : movement.pending
          ? const PendingIcon()
          : order == null
          ? null
          : const Icon(Icons.chevron_right),
      onTap: order == null ? null : () => context.push(Routes.workOrder(woId!)),
    );
  }
}

/// What is there now, and why it is not what the stock says.
class _CountDialog extends StatefulWidget {
  const _CountDialog(this.quantity);

  final int quantity;

  @override
  State<_CountDialog> createState() => _CountDialogState();
}

class _CountDialogState extends State<_CountDialog> {
  static const _other = 'Outro motivo';
  static const _reasons = ['Contei e havia outra quantidade', 'Partiu-se ou estragou-se', 'Perdeu-se', _other];

  final _form = GlobalKey<FormState>();
  late final _counted = TextEditingController(text: '${widget.quantity < 0 ? 0 : widget.quantity}');
  final _note = TextEditingController();
  String _reason = _reasons.first;

  @override
  void dispose() {
    _counted.dispose();
    _note.dispose();
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(context, (
      counted: int.parse(_counted.text),
      reason: _reason == _other ? _note.text.trim() : _reason,
    ));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Acertar quantidade'),
    scrollable: true,
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: _counted,
            autofocus: true,
            maxLength: 4,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              labelText: 'Quantas tem agora',
              helperText: 'No stock estão ${widget.quantity}',
              counterText: '',
            ),
            validator: (text) => int.tryParse(text ?? '') == null ? TechStrings.required : null,
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _reason,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Motivo'),
            items: [
              for (final reason in _reasons)
                DropdownMenuItem(
                  value: reason,
                  child: Text(reason, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (reason) => setState(() => _reason = reason!),
          ),
          if (_reason == _other) ...[
            const SizedBox(height: 12),
            TextFormField(
              controller: _note,
              maxLength: 200,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Qual?',
                helperText: TechStrings.noPersonalData,
                helperMaxLines: 2,
                counterText: '',
              ),
              validator: (text) => (text ?? '').trim().isEmpty ? TechStrings.required : null,
            ),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text(CoreStrings.cancel)),
      FilledButton(onPressed: _save, child: const Text(TechStrings.save)),
    ],
  );
}

class _ThresholdDialog extends StatefulWidget {
  const _ThresholdDialog(this.threshold);

  final int? threshold;

  @override
  State<_ThresholdDialog> createState() => _ThresholdDialogState();
}

class _ThresholdDialogState extends State<_ThresholdDialog> {
  late final _threshold = TextEditingController(text: widget.threshold?.toString());

  @override
  void dispose() {
    _threshold.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Aviso de stock baixo'),
    scrollable: true,
    content: TextField(
      controller: _threshold,
      autofocus: true,
      maxLength: 3,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      decoration: const InputDecoration(
        labelText: 'Avisar com quantas, ou menos',
        helperText: 'Vazio: sem aviso',
        counterText: '',
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text(CoreStrings.cancel)),
      FilledButton(
        onPressed: () => Navigator.pop(context, (threshold: int.tryParse(_threshold.text))),
        child: const Text(TechStrings.save),
      ),
    ],
  );
}
