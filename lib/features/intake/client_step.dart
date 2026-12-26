import 'dart:async';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/widgets/client_fields.dart';
import '../../app/widgets/client_tile.dart';
import '../../application/workorders/intake_actions.dart';
import '../../domain/clients/client_rules.dart';

/// A client that exists, or a new one on the same screen.
class ClientStep extends StatefulWidget {
  const ClientStep({super.key, required this.title, required this.clients, required this.onDone});

  final String title;
  final DocList<TechClient> clients;
  final ValueChanged<IntakeClient> onDone;

  @override
  State<ClientStep> createState() => _ClientStepState();
}

class _ClientStepState extends State<ClientStep> {
  final _query = TextEditingController();
  final _fields = GlobalKey<ClientFieldsState>();
  late bool _isNew = widget.clients.docs.isEmpty;
  bool _isAsking = false;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _continue() async {
    final fields = _fields.currentState!;
    if (_isAsking || !fields.validate()) return;
    final same = findDuplicates(widget.clients, fields.draft);
    if (same.isNotEmpty) {
      _isAsking = true;
      final choice = await askDuplicate(context, same, use: 'Usar este');
      _isAsking = false;
      if (!mounted || choice == null) return;
      if (choice == DuplicateChoice.useExisting) {
        widget.onDone(ExistingClient(same.first));
        return;
      }
    }
    widget.onDone(NewClient(fields.draft, fields.answer));
  }

  @override
  Widget build(BuildContext context) {
    if (_isNew) {
      return FormScaffold(
        title: '${widget.title} · Novo cliente',
        action: 'Continuar',
        onAction: () => unawaited(_continue()),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (widget.clients.docs.isNotEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => setState(() => _isNew = false),
                  icon: const Icon(Icons.search),
                  label: const Text('Escolher um cliente existente'),
                ),
              ),
            const SizedBox(height: 8),
            ClientFields(key: _fields, clients: widget.clients),
          ],
        ),
      );
    }
    final found = [...widget.clients.docs.where((client) => ClientRules.matches(client.value, _query.text))];
    return Scaffold(
      appBar: AppBar(title: Text('${widget.title} · Cliente')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: ClientSearchField(controller: _query, onChanged: () => setState(() {})),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: found.length + 1,
              itemBuilder: (context, index) => index == 0
                  ? ListTile(
                      leading: const Icon(Icons.person_add_outlined),
                      title: const Text('Novo cliente'),
                      onTap: () => setState(() => _isNew = true),
                    )
                  : ClientTile(found[index - 1], onTap: () => widget.onDone(ExistingClient(found[index - 1]))),
            ),
          ),
        ],
      ),
    );
  }
}
