import 'dart:async';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/routes.dart';
import '../../app/strings.dart';
import '../../app/widgets/date_field.dart';
import '../../app/widgets/form_fields_view.dart';
import '../../app/widgets/missing_page.dart';
import '../../app/widgets/supplier_field.dart';
import '../../application/files/claim_files.dart';
import '../../domain/claims/claim_rules.dart';
import '../../domain/parts/part_rules.dart';
import '../../domain/workorders/work_order_rules.dart';
import 'claim_dialogs.dart';
import 'claim_files_section.dart';
import 'claim_flow.dart';

/// Opens a claim to the supplier of a part (RF-TECH-79, 80).
class ClaimFormPage extends ConsumerStatefulWidget {
  const ClaimFormPage(this.orderId, this.partId, {super.key});

  final String orderId;
  final String partId;

  @override
  ConsumerState<ClaimFormPage> createState() => _ClaimFormPageState();
}

class _ClaimFormPageState extends ConsumerState<ClaimFormPage> {
  final _form = GlobalKey<FormState>();
  final _description = TextEditingController();
  final _videos = <VideoDraft>[];
  late final ClaimFiles _files = ref.read(claimFilesProvider);

  ({String id, TechSupplier? supplier})? _supplier;
  LisbonDate? _boughtOn;
  bool _isPreparing = false;
  bool _isSaving = false;
  bool _isVideoMissing = false;

  @override
  void initState() {
    super.initState();
    unawaited(_files.dropLeftovers());
  }

  @override
  void dispose() {
    _description.dispose();
    // Of a form that was not saved.
    for (final video in _videos) {
      unawaited(_files.drop(video));
    }
    super.dispose();
  }

  Future<void> _addVideo(int others) async {
    if (ClaimRules.videoRoom(others + _videos.length) == 0) return showMessage(context, TechStrings.videosFull);
    final draft = await pickVideo(
      context,
      ref,
      onWork: () {
        if (mounted) setState(() => _isPreparing = true);
      },
    );
    if (!mounted) {
      if (draft != null) await _files.drop(draft);
      return;
    }
    setState(() {
      _isPreparing = false;
      if (draft != null) {
        _videos.add(draft);
        _isVideoMissing = false;
      }
    });
  }

  Future<void> _save(Doc<TechWorkOrder> order, Doc<TechPart> part, TechSupplierWarranty? warranty) async {
    if (_isSaving || _isPreparing) return;
    final isValid = _form.currentState!.validate();
    setState(() => _isVideoMissing = _videos.isEmpty);
    if (!isValid || _videos.isEmpty) return;
    setState(() => _isSaving = true);
    final videos = [..._videos];
    // From here on they belong to the claim.
    _videos.clear();
    final done = await openClaim(context, ref, order, part, (
      supplierId: _supplier?.id ?? part.value.supplierId!,
      supplierName: _supplier?.supplier?.name ?? part.value.supplierName ?? '',
      warranty: warranty,
      boughtOn: PartRules.isFromStock(part.value) ? _boughtOn : null,
      description: _description.text,
    ), videos);
    if (!mounted) {
      if (!done) await Future.wait(videos.map(_files.drop));
      return;
    }
    if (done) {
      context.pushReplacement(Routes.claim(part.id));
    } else {
      setState(() {
        _videos.addAll(videos);
        _isSaving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    ref
      ..listen(stockProvider, (_, _) {})
      ..listen(bridgeEventsProvider(widget.orderId), (_, _) {});
    return AsyncDocs(
      value: ref.watch(workOrdersProvider),
      builder: (context, orders) => AsyncDocs(
        value: ref.watch(partsProvider(widget.orderId)),
        builder: (context, parts) => AsyncDocs(
          value: ref.watch(claimsProvider),
          builder: (context, claims) {
            final order = orders.find(widget.orderId);
            final part = parts.find(widget.partId);
            if (order == null || part == null || part.value.deletedAt != null) {
              return const MissingPage('Esta peça já não existe.');
            }
            return _page(context, order, part, ClaimRules.videosOf(claims.docs, order.id));
          },
        ),
      ),
    );
  }

  Widget _page(BuildContext context, Doc<TechWorkOrder> order, Doc<TechPart> part, int others) {
    const gap = SizedBox(height: 12);
    final isFromStock = PartRules.isFromStock(part.value);
    final asksSupplier = isFromStock || part.value.supplierId == null;
    final supplier = _supplier?.supplier;
    final warranty = isFromStock ? supplier?.warranty : part.value.warranty;
    final start = ClaimRules.start(part.value, warranty: warranty, boughtOn: _boughtOn, today: today());
    final warning = asksSupplier && _supplier == null ? null : TechStrings.claimWarning(start);
    final scheme = Theme.of(context).colorScheme;
    return FormScaffold(
      title: 'Reclamar ao fornecedor',
      action: TechStrings.save,
      onAction: () => unawaited(_save(order, part, warranty)),
      child: Form(
        key: _form,
        child: FormFieldsView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.inventory_2_outlined),
              title: Text(TechStrings.partName(part.value)),
              subtitle: Text(
                [
                  WorkOrderRules.number(order.value),
                  if (isFromStock) 'do stock' else ?part.value.supplierName,
                  if (start.until case final until? when warning == null) 'garantia até ${PtFormat.date(until)}',
                ].join(' · '),
              ),
            ),
            if (asksSupplier) ...[
              gap,
              SupplierField(
                id: _supplier?.id,
                name: _supplier?.supplier?.name,
                onChanged: (id, supplier) =>
                    setState(() => _supplier = id == null ? null : (id: id, supplier: supplier)),
              ),
            ],
            if (isFromStock)
              OptionalDateField(
                label: 'Comprada a',
                value: _boughtOn,
                first: LisbonDate(today().year - 5, 1, 1),
                last: today(),
                onChanged: (on) => setState(() => _boughtOn = on),
              ),
            if (warning != null)
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 4),
                child: Semantics(
                  container: true,
                  liveRegion: true,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.warning_amber_outlined, color: scheme.error),
                      const SizedBox(width: 12),
                      Expanded(child: Text('$warning. Começa como pedido de exceção.')),
                    ],
                  ),
                ),
              ),
            gap,
            DescriptionField(_description),
            Semantics(header: true, child: Text('Vídeo da avaria', style: Theme.of(context).textTheme.titleMedium)),
            for (final (index, video) in _videos.indexed)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.videocam_outlined),
                title: Text('Vídeo ${index + 1}'),
                subtitle: Text(megabytes(video.bytes)),
                trailing: IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: 'Tirar o vídeo ${index + 1}',
                  onPressed: _isSaving
                      ? null
                      : () {
                          setState(() => _videos.remove(video));
                          unawaited(_files.drop(video));
                        },
                ),
              ),
            if (_isPreparing || _isSaving) ...[
              const LinearProgressIndicator(),
              const SizedBox(height: 4),
              Text(_isSaving ? 'A guardar…' : 'A preparar o vídeo…'),
            ],
            if (_isVideoMissing)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Semantics(
                  liveRegion: true,
                  child: Text('Anexe o vídeo enviado ao fornecedor', style: TextStyle(color: scheme.error)),
                ),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: _isPreparing || _isSaving ? null : () => unawaited(_addVideo(others)),
                icon: const Icon(Icons.video_call_outlined),
                label: Text(_videos.isEmpty ? 'Juntar vídeo' : 'Juntar outro vídeo'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
