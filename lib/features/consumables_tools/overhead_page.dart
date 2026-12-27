import 'dart:async';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/strings.dart';
import '../../app/widgets/date_field.dart';
import '../../app/widgets/feedback.dart';
import '../../app/widgets/form_fields_view.dart';
import '../../app/widgets/funding_field.dart';
import '../../app/widgets/invoices.dart';
import '../../app/widgets/missing_page.dart';
import '../../application/overhead/overhead_actions.dart';
import '../../domain/bridge/bridge_rules.dart';
import '../../domain/files/invoice_rules.dart';
import '../../domain/overhead/overhead_rules.dart';
import '../../domain/refusal.dart';

/// "Novo gasto", or one that exists (RF-TECH-67).
class OverheadPage extends ConsumerWidget {
  const OverheadPage({super.key, this.id, this.isTool = false});

  final String? id;

  /// What a new one starts as.
  final bool isTool;

  @override
  Widget build(BuildContext context, WidgetRef ref) => AsyncDocs(
    value: ref.watch(overheadsProvider),
    builder: (context, expenses) {
      final expense = expenses.find(id);
      if (id != null && (expense == null || expense.value.deletedAt != null)) {
        return const MissingPage('Este gasto já não existe.');
      }
      return _OverheadForm(expense, isTool: isTool);
    },
  );
}

class _OverheadForm extends ConsumerStatefulWidget {
  const _OverheadForm(this.initial, {required this.isTool});

  final Doc<TechOverheadExpense>? initial;
  final bool isTool;

  @override
  ConsumerState<_OverheadForm> createState() => _OverheadFormState();
}

class _OverheadFormState extends ConsumerState<_OverheadForm> {
  final _form = GlobalKey<FormState>();

  /// What the form started from.
  late final TechOverheadExpense? _before = widget.initial?.value;
  late final _description = TextEditingController(text: _before?.description);
  late final _quantity = TextEditingController(text: '${_before?.quantity ?? 1}');
  late final _store = TextEditingController(text: _before?.store);
  late final _notes = TextEditingController(text: _before?.notes);
  late TechOverheadKind _kind = _before?.kind ?? (widget.isTool ? TechOverheadKind.tool : TechOverheadKind.consumable);
  late Money? _total = _before?.totalCents;
  late LisbonDate _spentOn = _before?.spentOn ?? today();
  late LisbonDate? _warrantyUntil = _before?.warrantyUntil;
  late String? _funding = _before == null ? null : _before.fundingKey ?? FundingField.untoldKey;

  late final InvoiceDrafts _invoices;

  /// Something is being stored.
  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    _invoices = InvoiceDrafts(ref.read(invoicesProvider));
  }

  @override
  void dispose() {
    _invoices.dispose();
    for (final controller in [_description, _quantity, _store, _notes]) {
      controller.dispose();
    }
    super.dispose();
  }

  OverheadDraft get _draft => (
    kind: _kind,
    description: _description.text,
    quantity: int.parse(_quantity.text),
    total: _total!,
    spentOn: _spentOn,
    store: _store.text,
    fundingKey: FundingField.stored(_funding),
    notes: _notes.text,
    warrantyUntil: _warrantyUntil,
  );

  /// Another device may have changed it since the page opened.
  Future<bool> _change(Future<void> Function(OverheadActions actions, OverheadNow now) change) async {
    if (_isBusy) return false;
    setState(() => _isBusy = true);
    try {
      final succeeded = await attempt(context, () async {
        final id = widget.initial!.id;
        final expense = ref.read(overheadsProvider).value?.find(id);
        if (expense == null || expense.value != _before) throw const RefusedException(Refusal.expenseChanged);
        await change(ref.read(overheadActionsProvider), (
          expense: expense,
          events: ref.read(overheadEventsProvider(id)).value,
        ));
      });
      return succeeded && mounted;
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate() || _isBusy || _invoices.isWorking) return;
    var isKept = true;
    if (_before == null) {
      setState(() => _isBusy = true);
      final id = ref.read(overheadActionsProvider).record(_draft);
      isKept = await keepInvoices(ref, Purchase.expense(id, _spentOn), _invoices.take());
    } else if (!await _change((actions, now) => actions.correct(now, _draft))) {
      return;
    }
    if (!mounted) return;
    showMessage(
      context,
      _before != null
          ? 'Gasto alterado'
          : isKept
          ? 'Gasto registado'
          : 'Gasto registado. ${TechStrings.invoiceNotStored}',
    );
    context.pop();
  }

  Future<void> _delete() async {
    final event = ref.read(overheadEventsProvider(widget.initial!.id)).value?.find(_before!.bridgeEventId)?.value;
    final purchase = Purchase.expense(widget.initial!.id, _before!.spentOn);
    final accepted = await confirm(
      context,
      title: 'Eliminar este gasto?',
      body: [
        'Deixa de contar no lucro do mês.',
        if (BridgeRules.isOverheadTold(_before) && event?.status != BridgeEventStatus.pending)
          'Se a Finance já confirmou a compra, recebe um estorno para confirmar.',
        if (ref.read(invoicesOfProvider(purchase.owner)).value?.docs.isNotEmpty ?? false)
          'A fatura vai para o lixo do Google Drive.',
        if (_kind == TechOverheadKind.tool) 'Se só já não tem a ferramenta, use antes "Já não a tenho".',
      ].join(' '),
      action: TechStrings.delete,
    );
    if (!accepted || !mounted || !await _change((actions, now) => actions.delete(now))) return;
    if (!mounted) return;
    _offerUndo(widget.initial!.id);
    context.pop();
  }

  /// It outlives the page, so it keeps nothing of it.
  void _offerUndo(String id) {
    final container = ProviderScope.containerOf(context, listen: false);
    showUndo(
      context,
      'Gasto eliminado',
      () {
        final expense = container.read(overheadsProvider).value?.find(id);
        if (expense?.value.deletedAt == null) return;
        unawaited(container.read(overheadActionsProvider).restore((expense: expense!, events: null)));
      },
      onExpired: () {
        final expense = container.read(overheadsProvider).value?.find(id)?.value;
        if (expense?.deletedAt == null) return;
        container.read(invoicesProvider).removeAllOf(Purchase.expense(id, expense!.spentOn));
      },
    );
  }

  Future<void> _setGone() async {
    final reason = await showDialog<TechToolGoneReason>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Já não a tenho'),
        children: [
          for (final MapEntry(key: reason, value: label) in TechStrings.goneReasons.entries)
            SimpleDialogOption(onPressed: () => Navigator.pop(context, reason), child: Text(label)),
        ],
      ),
    );
    if (reason == null || !mounted) return;
    await _finishTool(reason, 'Saiu das suas ferramentas');
  }

  Future<void> _finishTool(TechToolGoneReason? reason, String done) async {
    if (!await _change((actions, now) => actions.setGone(now, reason)) || !mounted) return;
    showMessage(context, done);
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.initial?.id;
    final event = id == null ? null : ref.watch(overheadEventsProvider(id)).value?.find(_before?.bridgeEventId)?.value;
    final isTold = _before != null && BridgeRules.isOverheadTold(_before);
    final isTool = _kind == TechOverheadKind.tool;
    final others = [...?ref.watch(overheadsProvider).value?.docs.map((expense) => expense.value)];
    const gap = SizedBox(height: 12);
    return FormScaffold(
      title: _before == null ? 'Novo gasto' : _before.description,
      actions: [
        if (_before != null)
          PopupMenuButton<void>(
            enabled: !_isBusy,
            itemBuilder: (_) => [
              PopupMenuItem(onTap: () => unawaited(_delete()), child: const Text(TechStrings.delete)),
            ],
          ),
      ],
      action: TechStrings.save,
      onAction: () => unawaited(_save()),
      child: Form(
        key: _form,
        child: FormFieldsView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            if (_isBusy) const LinearProgressIndicator(),
            SegmentedButton<TechOverheadKind>(
              segments: [
                for (final MapEntry(key: kind, value: label) in TechStrings.overheadKinds.entries)
                  ButtonSegment(value: kind, label: Text(label)),
              ],
              selected: {_kind},
              onSelectionChanged: (kinds) => setState(() => _kind = kinds.single),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _description,
              maxLength: 120,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: 'Descrição',
                hintText: isTool ? 'Pinça curva' : 'Fita dupla face',
                counterText: '',
              ),
              validator: (text) => (text ?? '').trim().isEmpty ? TechStrings.required : null,
            ),
            gap,
            TextFormField(
              controller: _quantity,
              maxLength: 4,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(labelText: 'Quantidade', counterText: ''),
              validator: (text) => (int.tryParse(text ?? '') ?? 0) < 1 ? 'Indique 1 ou mais.' : null,
            ),
            gap,
            EuroField(
              label: 'Total pago',
              helperText: 'Por tudo, com os portes',
              initialValue: _total,
              onChanged: (total) => _total = total,
            ),
            gap,
            FundingField(
              label: 'De onde saiu o dinheiro',
              value: _funding,
              untold: 'Já estava paga: não avisar',
              untoldHelp: 'Conta no lucro do mês, sem aviso para a Finance',
              onChanged: (key) => setState(() => _funding = key),
            ),
            if (isTold)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  [
                    ?TechStrings.bridgeStatuses[event?.status],
                    if (event != null && event.status != BridgeEventStatus.pending)
                      'Se mudar o total, a data ou a origem, a Finance recebe um estorno.',
                  ].join('. '),
                ),
              ),
            DateField(label: 'Comprado a', value: _spentOn, onChanged: (on) => setState(() => _spentOn = on)),
            gap,
            _StoreField(_store, others),
            if (isTool)
              OptionalDateField(
                label: 'Garantia até',
                value: _warrantyUntil,
                first: _spentOn,
                last: LisbonDate(_spentOn.year + 30, 12, 31),
                onChanged: (until) => setState(() => _warrantyUntil = until),
              ),
            gap,
            TextFormField(
              controller: _notes,
              maxLength: 500,
              minLines: 2,
              maxLines: 5,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Notas (opcional)', counterText: ''),
            ),
            gap,
            if (id == null) InvoiceDraftsField(_invoices) else InvoiceList(Purchase.expense(id, _before!.spentOn)),
            if (_before case TechOverheadExpense(kind: TechOverheadKind.tool, :final gone)) ...[
              const SizedBox(height: 24),
              if (gone == null)
                OutlinedButton(
                  onPressed: _isBusy ? null : () => unawaited(_setGone()),
                  child: const Text('Já não a tenho'),
                )
              else ...[
                Text('${TechStrings.goneReasons[gone.reason]} a ${PtFormat.date(gone.on)}. O gasto continua a contar.'),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: _isBusy ? null : () => unawaited(_finishTool(null, 'De volta às suas ferramentas')),
                  child: const Text('Afinal ainda a tenho'),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

/// Free text, with the shops already used: glue comes from anywhere, not only from the suppliers.
class _StoreField extends StatelessWidget {
  const _StoreField(this.controller, this.expenses);

  final TextEditingController controller;
  final List<TechOverheadExpense> expenses;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextFormField(
          controller: controller,
          maxLength: 80,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Loja (opcional)', counterText: ''),
        ),
        Wrap(
          spacing: 8,
          children: [
            for (final store in OverheadRules.stores(expenses, controller.text))
              if (normalizeText(store) != normalizeText(controller.text))
                ActionChip(label: Text(store), onPressed: () => controller.text = store),
          ],
        ),
      ],
    ),
  );
}
