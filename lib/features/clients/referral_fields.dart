import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/strings.dart';
import '../../domain/clients/client_rules.dart';
import 'clients_page.dart';

/// "Quem recomendou os seus serviços?" (RF-TECH-87), inside a [Form]. [answer] is complete once the
/// form is valid.
class ReferralFields extends StatefulWidget {
  const ReferralFields({super.key, required this.clients, this.initial, this.clientId});

  final DocList<TechClient> clients;
  final TechReferralAnswer? initial;

  /// The client that answers: it cannot be chosen.
  final String? clientId;

  @override
  State<ReferralFields> createState() => ReferralFieldsState();
}

class ReferralFieldsState extends State<ReferralFields> {
  late TechReferralSource _source = widget.initial?.source ?? TechReferralSource.unknown;
  late String? _clientId = widget.initial?.referredByClientId;
  late final _name = TextEditingController(text: widget.initial?.referredByName);
  late final _note = TextEditingController(text: widget.initial?.note);

  TechReferralAnswer get answer => switch (_source) {
    TechReferralSource.client => TechReferralAnswer(source: _source, referredByClientId: _clientId),
    TechReferralSource.person => TechReferralAnswer(source: _source, referredByName: ClientRules.cleanName(_name.text)),
    TechReferralSource.other => TechReferralAnswer(source: _source, note: _note.text.trim()),
    _ => TechReferralAnswer(source: _source),
  };

  @override
  void dispose() {
    _name.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pick(FormFieldState<String> field) async {
    FocusScope.of(context).unfocus();
    final id = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => _ClientPicker([...widget.clients.docs.where((client) => client.id != widget.clientId)]),
    );
    if (id == null || !mounted) return;
    setState(() => _clientId = id);
    field.didChange(id);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      DropdownButtonFormField<TechReferralSource>(
        initialValue: _source,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Quem recomendou os seus serviços?'),
        items: [
          for (final MapEntry(key: source, value: label) in TechStrings.referralSources.entries)
            DropdownMenuItem(value: source, child: Text(label)),
        ],
        onChanged: (source) => setState(() => _source = source ?? _source),
      ),
      if (_source == TechReferralSource.client)
        FormField<String>(
          key: const ValueKey(TechReferralSource.client),
          initialValue: _clientId,
          validator: (_) => widget.clients.find(_clientId) == null ? 'Escolha o cliente.' : null,
          builder: (field) => ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.person_search_outlined),
            title: Text(widget.clients.find(_clientId)?.value.name ?? 'Escolher cliente'),
            subtitle: field.hasError
                ? Text(field.errorText!, style: TextStyle(color: Theme.of(context).colorScheme.error))
                : null,
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _pick(field),
          ),
        ),
      if (_source == TechReferralSource.person)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: TextFormField(
            key: const ValueKey(TechReferralSource.person),
            controller: _name,
            maxLength: 80,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Nome da pessoa', counterText: ''),
            validator: (text) => (text ?? '').trim().isEmpty ? TechStrings.required : null,
          ),
        ),
      if (_source == TechReferralSource.other)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: TextFormField(
            key: const ValueKey(TechReferralSource.other),
            controller: _note,
            maxLength: 120,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Como chegou até si?', counterText: ''),
            validator: (text) => (text ?? '').trim().isEmpty ? TechStrings.required : null,
          ),
        ),
    ],
  );
}

class _ClientPicker extends StatefulWidget {
  const _ClientPicker(this.clients);

  final List<Doc<TechClient>> clients;

  @override
  State<_ClientPicker> createState() => _ClientPickerState();
}

class _ClientPickerState extends State<_ClientPicker> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final found = [...widget.clients.where((client) => ClientRules.matches(client.value, _query.text))];
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        children: [
          ClientSearchField(controller: _query, onChanged: () => setState(() {}), autofocus: true),
          const SizedBox(height: 8),
          Expanded(
            child: found.isEmpty
                ? const Center(child: Text('Nenhum cliente encontrado.'))
                : ListView.builder(
                    itemCount: found.length,
                    itemBuilder: (context, index) =>
                        ClientTile(found[index], onTap: () => Navigator.pop(context, found[index].id)),
                  ),
          ),
        ],
      ),
    );
  }
}

/// "Pessoa X (não é cliente)", "Cliente A", "Site"…
String referralText(TechReferralAnswer answer, DocList<TechClient> clients) => switch (answer.source) {
  TechReferralSource.client => clients.find(answer.referredByClientId)?.value.name ?? 'Cliente eliminado',
  TechReferralSource.person => '${answer.referredByName} (não é cliente)',
  TechReferralSource.other => answer.note ?? TechStrings.referralSources[answer.source]!,
  _ => TechStrings.referralSources[answer.source]!,
};
