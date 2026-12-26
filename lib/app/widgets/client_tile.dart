import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:material_ui/material_ui.dart';

import '../strings.dart';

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
