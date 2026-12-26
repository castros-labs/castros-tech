import 'dart:async';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/routes.dart';
import '../../app/strings.dart';
import '../../domain/clients/client_rules.dart';

/// Clients by name, with search by name or phone (RF-TECH-02).
class ClientsPage extends ConsumerStatefulWidget {
  const ClientsPage({super.key});

  @override
  ConsumerState<ClientsPage> createState() => _ClientsPageState();
}

class _ClientsPageState extends ConsumerState<ClientsPage> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  /// The keyboard of the search does not come back with the list.
  void _open(String route) {
    FocusScope.of(context).unfocus();
    unawaited(context.push(route));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Clientes')),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: () => _open(Routes.newClient),
      icon: const Icon(Icons.person_add_outlined),
      label: const Text('Novo cliente'),
    ),
    body: AsyncDocs(
      value: ref.watch(clientsProvider),
      builder: (context, clients) {
        if (clients.docs.isEmpty && clients.invalid == 0) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Text('Ainda não há clientes. Toque em "Novo cliente".', textAlign: TextAlign.center),
            ),
          );
        }
        final found = [...clients.docs.where((client) => ClientRules.matches(client.value, _query.text))];
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: ClientSearchField(controller: _query, onChanged: () => setState(() {})),
            ),
            InvalidNotice(clients.invalid),
            Expanded(
              child: found.isEmpty
                  ? const Center(child: Text('Nenhum cliente encontrado.'))
                  : ListView.builder(
                      // The last one stays clear of the button.
                      padding: const EdgeInsets.only(bottom: 88),
                      itemCount: found.length,
                      itemBuilder: (context, index) =>
                          ClientTile(found[index], onTap: () => _open(Routes.client(found[index].id))),
                    ),
            ),
          ],
        );
      },
    ),
  );
}

class ClientSearchField extends StatelessWidget {
  const ClientSearchField({super.key, required this.controller, required this.onChanged, this.autofocus = false});

  final TextEditingController controller;
  final VoidCallback onChanged;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    autofocus: autofocus,
    textInputAction: TextInputAction.search,
    decoration: InputDecoration(
      labelText: 'Nome ou telefone',
      prefixIcon: const Icon(Icons.search),
      suffixIcon: controller.text.isEmpty
          ? null
          : IconButton(
              icon: const Icon(Icons.close),
              tooltip: 'Limpar pesquisa',
              onPressed: () {
                controller.clear();
                onChanged();
              },
            ),
    ),
    onChanged: (_) => onChanged(),
  );
}

class ClientTile extends StatelessWidget {
  const ClientTile(this.client, {super.key, required this.onTap});

  final Doc<TechClient> client;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final TechClient(:name, :phoneE164, :email) = client.value;
    final contact = phoneE164 != null ? TechStrings.phone(phoneE164) : email;
    return ListTile(
      leading: Icon(Icons.person_outline, color: Theme.of(context).colorScheme.primary),
      title: Row(
        children: [
          Flexible(child: Text(name, overflow: TextOverflow.ellipsis)),
          if (client.pending) const PendingIcon(),
        ],
      ),
      subtitle: contact == null ? null : Text(contact, overflow: TextOverflow.ellipsis),
      onTap: onTap,
    );
  }
}
