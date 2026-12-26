import 'dart:async';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/routes.dart';
import '../../app/strings.dart';
import '../../app/widgets/client_fields.dart';
import '../../app/widgets/missing_page.dart';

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
  final _fields = GlobalKey<ClientFieldsState>();

  /// What the form started from. Saving writes only what was changed here, so that a change made
  /// meanwhile on another device stays.
  late final Doc<TechClient>? _before = widget.initial;
  bool _saving = false;

  Future<void> _save() async {
    final fields = _fields.currentState!;
    if (_saving || !fields.validate()) return;
    final draft = fields.draft;
    final actions = ref.read(clientActionsProvider);
    if (_before case final before?) {
      actions.update(before, draft);
      context.pop();
      return;
    }
    _saving = true;
    final same = findDuplicates(widget.clients, draft);
    if (same.isNotEmpty) {
      final choice = await askDuplicate(context, same, use: 'Abrir');
      if (!mounted) return;
      if (choice != DuplicateChoice.create) {
        _saving = false;
        if (choice == DuplicateChoice.useExisting) context.pushReplacement(Routes.client(same.first.id));
        return;
      }
    }
    context.pushReplacement(Routes.client(actions.create(draft, fields.answer)));
  }

  @override
  Widget build(BuildContext context) => FormScaffold(
    title: _before == null ? 'Novo cliente' : 'Editar cliente',
    action: TechStrings.save,
    onAction: () => unawaited(_save()),
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: ClientFields(key: _fields, clients: widget.clients, initial: _before?.value),
    ),
  );
}
