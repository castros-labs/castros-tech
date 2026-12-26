import 'dart:async';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/routes.dart';
import '../../app/strings.dart';
import '../../app/widgets/device_icon.dart';
import '../../app/widgets/feedback.dart';
import '../../app/widgets/missing_page.dart';
import '../../domain/clients/client_rules.dart';
import 'referral_fields.dart';
import 'reward_dialog.dart';

/// Contacts, devices and recommendations of a client (RF-TECH-01…04, 87…89).
class ClientPage extends ConsumerStatefulWidget {
  const ClientPage(this.id, {super.key});

  final String id;

  @override
  ConsumerState<ClientPage> createState() => _ClientPageState();
}

class _ClientPageState extends ConsumerState<ClientPage> {
  bool _deleting = false;

  Future<void> _delete(String name, int devices) async {
    final confirmed = await confirm(
      context,
      title: 'Eliminar $name?',
      body: [
        if (devices == 1) 'O equipamento deste cliente também é eliminado, com o código de desbloqueio.',
        if (devices > 1) 'Os $devices equipamentos deste cliente também são eliminados, com os códigos de desbloqueio.',
        'Não é possível desfazer.',
      ].join(' '),
      action: TechStrings.delete,
    );
    if (!confirmed || !mounted) return;
    setState(() => _deleting = true);
    final deleted = await attempt(context, () => ref.read(clientActionsProvider).delete(widget.id));
    if (!mounted) return;
    if (deleted) {
      showMessage(context, 'Cliente eliminado');
      context.pop();
    } else {
      setState(() => _deleting = false);
    }
  }

  @override
  Widget build(BuildContext context) => AsyncDocs(
    value: ref.watch(clientsProvider),
    builder: (context, clients) {
      final client = clients.find(widget.id);
      if (client == null) return const MissingPage('Este cliente já não existe.');
      final devices = ref.watch(devicesProvider);
      final own = [...?devices.value?.docs.where((device) => device.value.clientId == client.id)];
      return Scaffold(
        appBar: AppBar(
          title: Text(client.value.name),
          actions: [
            if (client.pending) const PendingIcon(),
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              tooltip: TechStrings.edit,
              onPressed: () => context.push(Routes.editClient(client.id)),
            ),
            PopupMenuButton<void>(
              enabled: !_deleting,
              itemBuilder: (context) => [
                PopupMenuItem(
                  onTap: () => unawaited(_delete(client.value.name, own.length)),
                  child: const Text('Eliminar cliente'),
                ),
              ],
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            if (_deleting) const LinearProgressIndicator(),
            _Contacts(client.value),
            const _Title('Equipamentos'),
            if (devices.hasError) const ListTile(title: Text(CoreStrings.loadFailed)),
            for (final device in own)
              ListTile(
                leading: Icon(deviceIcon(device.value.category)),
                title: Row(
                  children: [
                    Flexible(child: Text(TechStrings.deviceName(device.value), overflow: TextOverflow.ellipsis)),
                    if (device.pending) const PendingIcon(),
                  ],
                ),
                subtitle: Text(TechStrings.categories[device.value.category]!),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push(Routes.device(device.id)),
              ),
            ListTile(
              leading: const Icon(Icons.add),
              title: const Text('Adicionar equipamento'),
              onTap: () => context.push(Routes.newDevice(client.id)),
            ),
            _Referral(client, clients),
            _Recommendations(client, clients),
          ],
        ),
      );
    },
  );
}

class _Title extends StatelessWidget {
  const _Title(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 24, 16, 4),
    child: Semantics(header: true, container: true, child: Text(text, style: Theme.of(context).textTheme.titleMedium)),
  );
}

class _Contacts extends StatelessWidget {
  const _Contacts(this.client);

  final TechClient client;

  Future<void> _open(BuildContext context, Uri link) async {
    if (await openLink(link) || !context.mounted) return;
    showMessage(context, 'Não há nenhuma app neste telemóvel para isso.');
  }

  @override
  Widget build(BuildContext context) {
    final TechClient(:phoneE164, :email, :notes) = client;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (phoneE164 != null) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: () => _open(context, Uri.https('wa.me', phoneE164.substring(1))),
                  icon: const Icon(Icons.chat_outlined),
                  label: const Text('WhatsApp'),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => _open(context, Uri(scheme: 'tel', path: phoneE164)),
                  icon: const Icon(Icons.call_outlined),
                  label: const Text('Ligar'),
                ),
              ],
            ),
          ),
          ListTile(leading: const Icon(Icons.phone_outlined), title: Text(TechStrings.phone(phoneE164))),
        ],
        if (email != null) ListTile(leading: const Icon(Icons.mail_outline), title: Text(email)),
        if (phoneE164 == null && email == null)
          const ListTile(leading: Icon(Icons.phone_disabled_outlined), title: Text('Sem telefone nem e-mail')),
        if (notes != null) ListTile(leading: const Icon(Icons.notes), title: Text(notes)),
      ],
    );
  }
}

/// Who recommended the owner to this client, and what was answered before.
class _Referral extends StatelessWidget {
  const _Referral(this.client, this.clients);

  final Doc<TechClient> client;
  final DocList<TechClient> clients;

  @override
  Widget build(BuildContext context) {
    final TechReferral(:answer, :history) = client.value.referral;
    final referrer = clients.find(answer.referredByClientId);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Title('Recomendado por'),
        ListTile(
          leading: const Icon(Icons.record_voice_over_outlined),
          title: Text(referralText(answer, clients)),
          trailing: TextButton(onPressed: () => context.push(Routes.referral(client.id)), child: const Text('Alterar')),
          onTap: referrer == null ? null : () => context.push(Routes.client(referrer.id)),
        ),
        if (history != null && history.isNotEmpty)
          ExpansionTile(
            leading: const Icon(Icons.history),
            title: const Text('Respostas anteriores'),
            children: [
              for (final change in history.reversed)
                ListTile(
                  title: Text('${referralText(change.from, clients)} → ${referralText(change.to, clients)}'),
                  subtitle: Text(_day(change.at)),
                ),
            ],
          ),
      ],
    );
  }

  static String _day(DateTime at) {
    final local = at.toLocal();
    return PtFormat.date(LisbonDate(local.year, local.month, local.day));
  }
}

/// The clients this one brought, and how they were thanked.
class _Recommendations extends ConsumerWidget {
  const _Recommendations(this.client, this.clients);

  final Doc<TechClient> client;
  final DocList<TechClient> clients;

  Future<void> _addReward(BuildContext context, WidgetRef ref) async {
    final reward = await showDialog<({LisbonDate on, String note})>(
      context: context,
      builder: (context) => const RewardDialog(),
    );
    if (reward != null) ref.read(clientActionsProvider).addReward(client, reward.on, reward.note);
  }

  Future<void> _removeReward(BuildContext context, WidgetRef ref, TechReferralReward reward) async {
    final confirmed = await confirm(
      context,
      title: 'Eliminar agradecimento?',
      body: '${reward.note} · ${PtFormat.date(reward.on)}',
      action: TechStrings.delete,
    );
    if (confirmed) ref.read(clientActionsProvider).removeReward(client, reward);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final brought = [...clients.docs.where((other) => ClientRules.wasRecommendedBy(other.value, client.id))];
    final rewards = client.value.referralRewards ?? const [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Title('Recomendações: ${brought.length}'),
        for (final other in brought)
          ListTile(
            leading: const Icon(Icons.person_outline),
            title: Text(other.value.name),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Routes.client(other.id)),
          ),
        for (final reward in rewards)
          ListTile(
            leading: const Icon(Icons.card_giftcard),
            title: Text(reward.note),
            subtitle: Text(PtFormat.date(reward.on)),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline),
              tooltip: 'Eliminar agradecimento',
              onPressed: () => _removeReward(context, ref, reward),
            ),
          ),
        ListTile(
          leading: const Icon(Icons.add),
          title: const Text('Registar agradecimento'),
          onTap: () => _addReward(context, ref),
        ),
      ],
    );
  }
}
