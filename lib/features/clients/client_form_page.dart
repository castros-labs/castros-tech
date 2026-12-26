import 'dart:async';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/routes.dart';
import '../../app/strings.dart';
import '../../app/widgets/missing_page.dart';
import '../../domain/clients/client_rules.dart';
import 'referral_fields.dart';

/// New client, or the contacts of one that exists (RF-TECH-01, 02, 87).
class ClientFormPage extends ConsumerWidget {
  const ClientFormPage({super.key, this.id});

  final String? id;

  @override
  Widget build(BuildContext context, WidgetRef ref) => AsyncDocs(
    value: ref.watch(clientsProvider),
    builder: (context, clients) {
      final client = clients.find(id);
      if (id != null && client == null) return const MissingPage('Este cliente já não existe.');
      return _ClientForm(initial: client, clients: clients);
    },
  );
}

class _ClientForm extends ConsumerStatefulWidget {
  const _ClientForm({required this.initial, required this.clients});

  final Doc<TechClient>? initial;
  final DocList<TechClient> clients;

  @override
  ConsumerState<_ClientForm> createState() => _ClientFormState();
}

class _ClientFormState extends ConsumerState<_ClientForm> {
  static final _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

  final _form = GlobalKey<FormState>();
  final _referral = GlobalKey<ReferralFieldsState>();

  /// What the form started from. Saving writes only what was changed here, so that a change made
  /// meanwhile on another device stays.
  late final Doc<TechClient>? _before = widget.initial;
  late final _name = TextEditingController(text: _before?.value.name);
  late final _phone = TextEditingController(text: _phoneText(_before?.value.phoneE164));
  late final _email = TextEditingController(text: _before?.value.email);
  late final _notes = TextEditingController(text: _before?.value.notes);
  bool _saving = false;

  static String? _phoneText(String? phone) => phone == null ? null : TechStrings.phone(phone);

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    final draft = (name: _name.text, phoneE164: normalizePhone(_phone.text), email: _email.text, notes: _notes.text);
    final actions = ref.read(clientActionsProvider);
    if (_before case final before?) {
      actions.update(before, draft);
      context.pop();
      return;
    }
    _saving = true;
    final same = [
      ...widget.clients.docs.where(
        (client) => ClientRules.isDuplicate(client.value, name: draft.name, phoneE164: draft.phoneE164),
      ),
    ];
    if (same.isNotEmpty) {
      final choice = await _askDuplicate(same);
      if (!mounted) return;
      if (choice != _Duplicate.create) {
        _saving = false;
        if (choice == _Duplicate.open) context.pushReplacement(Routes.client(same.first.id));
        return;
      }
    }
    final id = actions.create(draft, _referral.currentState!.answer);
    context.pushReplacement(Routes.client(id));
  }

  Future<_Duplicate?> _askDuplicate(List<Doc<TechClient>> same) {
    final TechClient(:name, :phoneE164, :email) = same.first.value;
    return showDialog<_Duplicate>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Já existe: $name'),
        content: Text(
          [
            _phoneText(phoneE164) ?? email ?? 'Sem telefone nem e-mail.',
            if (same.length > 1) 'E mais ${same.length - 1} com o mesmo nome ou telefone.',
          ].join('\n'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, _Duplicate.create), child: const Text('Criar na mesma')),
          FilledButton(onPressed: () => Navigator.pop(context, _Duplicate.open), child: const Text('Abrir')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FormScaffold(
    title: _before == null ? 'Novo cliente' : 'Editar cliente',
    action: TechStrings.save,
    onAction: () => unawaited(_save()),
    child: Form(
      key: _form,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: _name,
              autofocus: _before == null,
              maxLength: 80,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(labelText: 'Nome', counterText: ''),
              validator: (text) => (text ?? '').trim().isEmpty ? TechStrings.required : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(labelText: 'Telefone (opcional)'),
              validator: (text) => (text ?? '').trim().isEmpty || normalizePhone(text!) != null
                  ? null
                  : 'Número inválido. Se for de outro país, comece pelo indicativo: +34…',
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              maxLength: 254,
              autocorrect: false,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(labelText: 'E-mail (opcional)', counterText: ''),
              validator: (text) =>
                  (text ?? '').trim().isEmpty || _emailPattern.hasMatch(text!.trim()) ? null : 'E-mail inválido.',
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _notes,
              maxLength: 1000,
              minLines: 2,
              maxLines: 6,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Notas (opcional)', counterText: ''),
            ),
            if (_before == null) ...[
              const SizedBox(height: 24),
              ReferralFields(key: _referral, clients: widget.clients),
            ],
          ],
        ),
      ),
    ),
  );
}

enum _Duplicate { open, create }
