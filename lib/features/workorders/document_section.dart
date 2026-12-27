import 'dart:async';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/strings.dart';
import '../../app/widgets/section_title.dart';
import '../../application/files/order_files.dart';
import '../../domain/files/document_rules.dart';
import '../../domain/workorders/work_order_rules.dart';
import 'document_flow.dart';

/// The PDFs for the client (RF-TECH-35, 36, 38).
class DocumentSection extends StatelessWidget {
  const DocumentSection(this.order, {super.key, this.kinds = TechDocumentKind.values});

  final Doc<TechWorkOrder> order;
  final List<TechDocumentKind> kinds;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [const SectionTitle('Documentos'), for (final kind in kinds) _Document(order, kind)],
  );
}

class _Document extends ConsumerStatefulWidget {
  const _Document(this.order, this.kind);

  final Doc<TechWorkOrder> order;
  final TechDocumentKind kind;

  @override
  ConsumerState<_Document> createState() => _DocumentState();
}

class _DocumentState extends ConsumerState<_Document> {
  bool _isWorking = false;

  Future<void> _use(DocumentUse use) async {
    setState(() => _isWorking = true);
    try {
      await useDocument(context, ref, widget.order, widget.kind, use);
    } finally {
      if (mounted) setState(() => _isWorking = false);
    }
  }

  String _state(DocumentVersions versions, DocumentIssue? issue) {
    final latest = versions.latest;
    if (latest == null) return issue == null ? 'Ainda não foi criado.' : TechStrings.documentIssue(issue);
    if (versions.isStale) return 'Desatualizado: a reparação mudou depois da versão ${latest.version}.';
    final waiting = OrderFiles.waitingDocument(
      ref.watch(uploadsProvider).value ?? const [],
      widget.order.id,
      versions.id!,
    );
    return [
      'Versão ${latest.version}, ${PtFormat.date(WorkOrderRules.dayOf(latest.generatedAt))}',
      if (latest.file == null) waiting == null ? 'Por enviar.' : uploadState(waiting),
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final Doc(value: order, id: _) = widget.order;
    final stored = ref.watch(documentsProvider(widget.order.id)).value;
    final issue = DocumentRules.issue(widget.kind, order);
    if (stored == null) return const SizedBox.shrink();
    final versions = OrderFiles.versions(
      stored,
      widget.kind,
      OrderFiles.model(
        widget.kind,
        widget.order,
        ref.watch(documentSourcesProvider(order.deviceId)),
        at: order.lastStatusChangeAt,
      ),
    );
    // Cancelled before there was one: there is nothing to say.
    if (issue == DocumentIssue.cancelled && versions.latest == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          leading: const Icon(Icons.description_outlined),
          title: Text(TechStrings.documents[widget.kind]!),
          subtitle: Text(
            _state(versions, issue),
            style: versions.isStale ? TextStyle(color: theme.colorScheme.error) : null,
          ),
        ),
        if (issue == null)
          Padding(
            padding: const EdgeInsets.fromLTRB(72, 0, 16, 8),
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                if (versions.isStale)
                  OutlinedButton(
                    onPressed: _isWorking ? null : () => unawaited(_use(DocumentUse.create)),
                    child: Text('Criar versão ${versions.next}'),
                  )
                else ...[
                  OutlinedButton(
                    onPressed: _isWorking ? null : () => unawaited(_use(DocumentUse.view)),
                    child: const Text('Ver'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _isWorking ? null : () => unawaited(_use(DocumentUse.share)),
                    icon: const Icon(Icons.share_outlined),
                    label: const Text('Partilhar'),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}
