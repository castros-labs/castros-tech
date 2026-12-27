import 'dart:async';
import 'dart:io';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../application/files/invoices.dart';
import '../../domain/files/invoice_rules.dart';
import '../../domain/refusal.dart';
import '../../domain/workorders/work_order_rules.dart';
import '../providers.dart';
import '../strings.dart';
import 'feedback.dart';

const _pdf = 'application/pdf';

/// Asks for an invoice: paper with the camera, or a file. Null when the owner goes back or it was
/// refused. [onWork] is told when there is something to prepare.
Future<InvoiceDraft?> _pick(BuildContext context, WidgetRef ref, {required VoidCallback onWork}) async {
  final picker = ref.read(photoPickerProvider);
  final invoices = ref.read(invoicesProvider);
  final useCamera = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Tirar fotografia'),
              subtitle: const Text('Uma por página. A câmara volta a abrir até carregar em voltar.'),
              onTap: () => Navigator.pop(context, true),
            ),
            ListTile(
              leading: const Icon(Icons.upload_file_outlined),
              title: const Text('Escolher ficheiro'),
              subtitle: const Text('PDF ou imagem'),
              onTap: () => Navigator.pop(context, false),
            ),
          ],
        ),
      ),
    ),
  );
  if (useCamera == null) return null;
  final pages = <File>[];
  File? file;
  try {
    if (useCamera) {
      while (pages.length < InvoiceRules.maxPages) {
        final page = await picker.shootPage();
        if (page == null) break;
        pages.add(page);
      }
    } else {
      file = await picker.chooseInvoice();
    }
  } on PlatformException {
    // The pages before it are still good.
    if (pages.isEmpty) {
      if (context.mounted) {
        showMessage(
          context,
          useCamera ? 'Não foi possível abrir a câmara.' : TechStrings.refusal(Refusal.fileUnreadable),
        );
      }
      return null;
    }
  }
  if (pages.isEmpty && file == null) return null;
  onWork();
  InvoiceDraft? draft;
  Future<void> prepare() async =>
      draft = file == null ? await invoices.fromPhotos(pages) : await invoices.fromFile(file);
  if (context.mounted) {
    await attempt(context, prepare);
  } else {
    await prepare();
  }
  return draft;
}

/// Opens or shares [file] and says so when it cannot.
Future<void> _give(BuildContext context, File file, String name, {bool share = false}) async {
  final isGiven = share
      ? await shareFile(file, name: name, mimeType: _pdf)
      : await viewFile(file, name: name, mimeType: _pdf);
  if (!isGiven && context.mounted) {
    showMessage(context, share ? 'Não foi possível partilhar.' : 'Nenhuma app deste telemóvel abre PDF.');
  }
}

/// Stores the [drafts] of a purchase that was just recorded. False when one of them was lost.
Future<bool> keepInvoices(WidgetRef ref, Purchase purchase, List<InvoiceDraft> drafts) async {
  if (drafts.isEmpty) return true;
  final uploads = ref.read(driveUploadsProvider);
  final isKept = await ref.read(invoicesProvider).add(purchase, drafts);
  unawaited(uploads.askOnce());
  return isKept;
}

/// The invoices of a purchase that is still being filled in. Those that are left when the form closes
/// are deleted.
class InvoiceDrafts extends ChangeNotifier {
  InvoiceDrafts(this._invoices);

  final Invoices _invoices;
  final _drafts = <InvoiceDraft>[];
  bool _isWorking = false;
  bool _isClosed = false;

  /// One is being prepared: the purchase waits for it.
  bool get isWorking => _isWorking;

  /// From here on they are the caller's.
  List<InvoiceDraft> take() {
    final taken = [..._drafts];
    _drafts.clear();
    return taken;
  }

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final draft = await _pick(context, ref, onWork: () => _setWorking(true));
    if (_isClosed) {
      if (draft != null) await _invoices.drop(draft);
      return;
    }
    if (draft != null) _drafts.add(draft);
    _setWorking(false);
  }

  void _setWorking(bool isWorking) {
    if (_isClosed) return;
    _isWorking = isWorking;
    notifyListeners();
  }

  void _remove(InvoiceDraft draft) {
    _drafts.remove(draft);
    unawaited(_invoices.drop(draft));
    notifyListeners();
  }

  @override
  void dispose() {
    _isClosed = true;
    for (final draft in _drafts) {
      unawaited(_invoices.drop(draft));
    }
    super.dispose();
  }
}

/// "Juntar fatura" in the form of a purchase (RF-TECH-19).
class InvoiceDraftsField extends ConsumerWidget {
  const InvoiceDraftsField(this.drafts, {super.key});

  final InvoiceDrafts drafts;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ListenableBuilder(
    listenable: drafts,
    builder: (context, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, draft) in drafts._drafts.indexed)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.receipt_long_outlined),
            title: Text('Fatura ${index + 1}'),
            subtitle: Text(switch (draft.pages) {
              null => 'PDF',
              1 => '1 página',
              final pages => '$pages páginas',
            }),
            onTap: () async {
              final file = await ref.read(invoicesProvider).openDraft(draft);
              if (file != null && context.mounted) await _give(context, file, 'fatura.pdf');
            },
            trailing: IconButton(
              icon: const Icon(Icons.close),
              tooltip: 'Tirar a fatura ${index + 1}',
              onPressed: () => drafts._remove(draft),
            ),
          ),
        if (drafts.isWorking) const LinearProgressIndicator(),
        if (InvoiceRules.room(drafts._drafts.length) > 0)
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: drafts.isWorking ? null : () => unawaited(drafts._add(context, ref)),
              icon: const Icon(Icons.attach_file),
              label: Text(drafts._drafts.isEmpty ? 'Juntar fatura (opcional)' : 'Juntar outra fatura'),
            ),
          )
        else
          const Text(TechStrings.invoicesFull),
      ],
    ),
  );
}

/// The invoices of [purchase], and "Juntar fatura".
class InvoiceList extends ConsumerStatefulWidget {
  const InvoiceList(this.purchase, {super.key, this.askPurchase});

  final Purchase purchase;

  /// What a new one is the invoice of, when that can be more than [purchase]. Null: nothing after all.
  final Future<Purchase?> Function(BuildContext context)? askPurchase;

  @override
  ConsumerState<InvoiceList> createState() => _InvoiceListState();
}

class _InvoiceListState extends ConsumerState<InvoiceList> {
  bool _isBusy = false;

  Future<void> _run(Future<void> Function() work) async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      await work();
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _add() async {
    final purchase = widget.askPurchase == null ? widget.purchase : await widget.askPurchase!(context);
    if (purchase == null || !mounted) return;
    final invoices = ref.read(invoicesProvider);
    final uploads = ref.read(driveUploadsProvider);
    final draft = await _pick(context, ref, onWork: () {});
    if (draft == null) return;
    final isKept = await invoices.add(purchase, [draft]);
    if (mounted) showMessage(context, isKept ? 'Fatura guardada' : TechStrings.invoiceNotStored);
    if (isKept) await uploads.askOnce();
  }

  Future<void> _open(Doc<TechInvoice> invoice, {bool share = false}) async {
    final name = invoice.value.file?.name ?? widget.purchase.place(invoice.id).name;
    String? failure;
    for (var isRetry = false; ; isRetry = true) {
      try {
        final file = await ref.read(invoicesProvider).open(invoice);
        if (!mounted) return;
        if (file != null) return await _give(context, file, name, share: share);
        failure = 'Ainda só está no telemóvel que a juntou.';
      } on DriveException catch (error) {
        if (!mounted) return;
        if (error.failure == DriveFailure.unauthorized && !isRetry) {
          if (await ref.read(driveUploadsProvider).authorize() && mounted) continue;
        }
        failure = driveFailure(error, 'a fatura');
      } on FileSystemException {
        failure = 'Não foi possível abrir a fatura.';
      }
      break;
    }
    if (mounted) showMessage(context, failure);
  }

  Future<void> _remove(Doc<TechInvoice> invoice) async {
    final parts = invoice.value.partIds?.length ?? 1;
    final confirmed = await confirm(
      context,
      title: 'Remover a fatura?',
      body: [
        if (parts > 1) 'É a fatura de $parts peças: sai de todas.',
        invoice.value.file == null
            ? 'Ainda não foi enviada para o Google Drive: não é possível recuperá-la.'
            : 'Vai para o lixo do Google Drive, onde fica 30 dias.',
      ].join(' '),
      action: 'Remover',
    );
    if (!confirmed || !mounted) return;
    await ref.read(invoicesProvider).remove(invoice);
    if (mounted) showMessage(context, 'Fatura removida');
  }

  String _state(Doc<TechInvoice> invoice, List<Upload> uploads) {
    final TechInvoice(:file, :addedAt, :partIds) = invoice.value;
    final waiting = file == null ? Invoices.waiting(uploads, invoice.id) : null;
    return [
      'Junta a ${PtFormat.date(WorkOrderRules.dayOf(addedAt))}',
      if (file == null) waiting == null ? 'Por enviar noutro telemóvel' : uploadState(waiting),
      if (partIds != null && partIds.length > 1) 'De ${partIds.length} peças',
    ].join('\n');
  }

  @override
  Widget build(BuildContext context) {
    final uploads = ref.watch(uploadsProvider).value ?? const [];
    return AsyncDocs(
      value: ref.watch(invoicesOfProvider(widget.purchase.owner)),
      builder: (context, stored) {
        final invoices = [...stored.docs.where((invoice) => widget.purchase.has(invoice.value))];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (index, invoice) in invoices.indexed)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.receipt_long_outlined),
                title: Text('Fatura ${index + 1}'),
                subtitle: Text(_state(invoice, uploads)),
                onTap: _isBusy ? null : () => unawaited(_run(() => _open(invoice))),
                trailing: PopupMenuButton<void>(
                  tooltip: 'Opções da fatura ${index + 1}',
                  enabled: !_isBusy,
                  itemBuilder: (_) => [
                    PopupMenuItem(onTap: () => unawaited(_run(() => _open(invoice))), child: const Text('Ver')),
                    PopupMenuItem(
                      onTap: () => unawaited(_run(() => _open(invoice, share: true))),
                      child: const Text('Partilhar'),
                    ),
                    PopupMenuItem(onTap: () => unawaited(_run(() => _remove(invoice))), child: const Text('Remover')),
                  ],
                ),
              ),
            if (_isBusy) const LinearProgressIndicator(),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: InvoiceRules.room(invoices.length) > 0
                  ? Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        onPressed: _isBusy ? null : () => unawaited(_run(_add)),
                        icon: const Icon(Icons.attach_file),
                        label: Text(invoices.isEmpty ? 'Juntar fatura' : 'Juntar outra fatura'),
                      ),
                    )
                  : const Text(TechStrings.invoicesFull),
            ),
          ],
        );
      },
    );
  }
}

/// The invoices of [purchase] on a page of their own. [name] is what was bought.
Future<void> openInvoices(
  BuildContext context,
  Purchase purchase, {
  required String name,
  Future<Purchase?> Function(BuildContext context)? askPurchase,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (context) => Scaffold(
      appBar: AppBar(title: const Text('Faturas')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(name),
            subtitle: Text('Compra de ${PtFormat.date(purchase.boughtOn)}'),
          ),
          InvoiceList(purchase, askPurchase: askPurchase),
        ],
      ),
    ),
  ),
);
