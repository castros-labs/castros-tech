import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/strings.dart';
import '../../app/widgets/section_title.dart';
import '../../domain/files/document_rules.dart';

/// What the PDFs for the client say about the owner (RF-TECH-35, 38).
class DocumentsPage extends ConsumerStatefulWidget {
  const DocumentsPage({super.key});

  @override
  ConsumerState<DocumentsPage> createState() => _DocumentsPageState();
}

class _DocumentsPageState extends ConsumerState<DocumentsPage> {
  static const _maxConditions = 10;
  static const _maxLength = 300;

  final _form = GlobalKey<FormState>();
  late final TechDocumentSettings? _before = ref.read(documentSettingsProvider);
  late final _phone = TextEditingController(
    text: _before?.phoneE164 == null ? '' : TechStrings.phone(_before!.phoneE164!),
  );
  late final _website = TextEditingController(text: _before?.website);
  late final _conditions = TextEditingController(
    text: (_before?.conditions ?? DocumentRules.defaultConditions).join('\n\n'),
  );

  @override
  void dispose() {
    _phone.dispose();
    _website.dispose();
    _conditions.dispose();
    super.dispose();
  }

  static List<String> _lines(String text) => [
    for (final line in text.split('\n'))
      if (line.trim().isNotEmpty) line.trim(),
  ];

  /// As people type it: the address of the page, without what comes before it.
  static String _site(String text) =>
      text.trim().replaceFirst(RegExp('^https?://', caseSensitive: false), '').replaceFirst(RegExp(r'/+$'), '');

  static String? _siteIssue(String? text) {
    final site = _site(text ?? '');
    if (site.isEmpty) return null;
    return RegExp(r'^[^\s:]+\.[^\s:]+$').hasMatch(site) && site.length >= 4 && site.length <= 60
        ? null
        : 'Site inválido. Exemplo: exemplo.pt';
  }

  static String? _conditionsIssue(String? text) {
    final lines = _lines(text ?? '');
    if (lines.length > _maxConditions) return 'No máximo $_maxConditions condições. Tem ${lines.length}.';
    final long = lines.indexWhere((line) => line.length > _maxLength);
    return long < 0 ? null : 'A condição ${long + 1} tem mais de $_maxLength letras.';
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final site = _site(_website.text);
    final conditions = _lines(_conditions.text);
    ref.read(setDocumentsProvider)(
      TechDocumentSettings(
        phoneE164: _phone.text.trim().isEmpty ? null : normalizePhone(_phone.text),
        website: site.isEmpty ? null : site,
        conditions: listEquals(conditions, DocumentRules.defaultConditions) ? null : conditions,
      ),
    );
    context.pop();
  }

  @override
  Widget build(BuildContext context) => FormScaffold(
    title: 'Documentos',
    action: TechStrings.save,
    onAction: _save,
    child: Form(
      key: _form,
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionTitle('No topo dos PDFs'),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Column(
                children: [
                  TextFormField(
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Telefone (opcional)',
                      helperText: 'O cliente vê-o no comprovativo e no resumo.',
                    ),
                    validator: (text) => (text ?? '').trim().isEmpty || normalizePhone(text!) != null
                        ? null
                        : 'Telefone inválido. Exemplo: 912 345 678',
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _website,
                    keyboardType: TextInputType.url,
                    autocorrect: false,
                    decoration: const InputDecoration(labelText: 'Site (opcional)', helperText: 'Vazio, não aparece.'),
                    validator: _siteIssue,
                  ),
                ],
              ),
            ),
            const SectionTitle('Condições do comprovativo'),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: TextFormField(
                controller: _conditions,
                minLines: 6,
                maxLines: null,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Condições',
                  helperText: 'Uma por parágrafo. São numeradas no PDF.',
                ),
                validator: _conditionsIssue,
              ),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
                child: TextButton(
                  onPressed: () => _conditions.text = DocumentRules.defaultConditions.join('\n\n'),
                  child: const Text('Repor o texto original'),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
