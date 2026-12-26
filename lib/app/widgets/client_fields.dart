import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../application/clients/client_actions.dart';
import '../../domain/clients/client_rules.dart';
import '../strings.dart';
import 'referral_fields.dart';

/// The form of a client (RF-TECH-01, 87). With [initial] it changes one that exists, and "Quem
/// recomendou?" is asked on its own page.
class ClientFields extends StatefulWidget {
  const ClientFields({super.key, required this.clients, this.initial});

  final DocList<TechClient> clients;
  final TechClient? initial;

  @override
  State<ClientFields> createState() => ClientFieldsState();
}

class ClientFieldsState extends State<ClientFields> {
  static final _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

  final _form = GlobalKey<FormState>();
  final _referral = GlobalKey<ReferralFieldsState>();
  late final _name = TextEditingController(text: widget.initial?.name);
  late final _phone = TextEditingController(text: _phoneText(widget.initial?.phoneE164));
  late final _email = TextEditingController(text: widget.initial?.email);
  late final _notes = TextEditingController(text: widget.initial?.notes);

  bool validate() => _form.currentState!.validate();

  ClientDraft get draft =>
      (name: _name.text, phoneE164: normalizePhone(_phone.text), email: _email.text, notes: _notes.text);

  /// Only of a new client.
  TechReferralAnswer get answer => _referral.currentState!.answer;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextFormField(
          controller: _name,
          autofocus: widget.initial == null,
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
        if (widget.initial == null) ...[
          const SizedBox(height: 24),
          ReferralFields(key: _referral, clients: widget.clients),
        ],
      ],
    ),
  );
}

String? _phoneText(String? phone) => phone == null ? null : TechStrings.phone(phone);

/// What to do with a new client that looks like one that exists (RF-TECH-01).
enum DuplicateChoice { useExisting, create }

/// The clients that look the same as [draft].
List<Doc<TechClient>> findDuplicates(DocList<TechClient> clients, ClientDraft draft) => [
  ...clients.docs.where(
    (client) => ClientRules.isDuplicate(client.value, name: draft.name, phoneE164: draft.phoneE164),
  ),
];

Future<DuplicateChoice?> askDuplicate(BuildContext context, List<Doc<TechClient>> same, {required String use}) {
  final TechClient(:name, :phoneE164, :email) = same.first.value;
  return showDialog<DuplicateChoice>(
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
        TextButton(
          onPressed: () => Navigator.pop(context, DuplicateChoice.create),
          child: const Text('Criar na mesma'),
        ),
        FilledButton(onPressed: () => Navigator.pop(context, DuplicateChoice.useExisting), child: Text(use)),
      ],
    ),
  );
}
