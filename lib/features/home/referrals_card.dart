import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/routes.dart';
import '../../app/strings.dart';
import '../../domain/clients/referral_stats.dart';

/// New clients and who recommends (RF-TECH-90). The name is of another client, so the eye hides it too.
class ReferralsCard extends ConsumerWidget {
  const ReferralsCard(this.orders, {super.key});

  final DocList<TechWorkOrder> orders;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(todayProvider);
    final clients = ref.watch(clientsProvider).value;
    if (clients == null) {
      return const HomeSection(
        title: TechStrings.referrals,
        children: [Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: LinearProgressIndicator())],
      );
    }
    final (:newClients, :recommended, :top) = ReferralStats.summary(
      clients.docs,
      orders.docs,
      today: today,
      // Without a date, the server did not confirm it yet.
      createdOn: (client) => client.createdAt == null ? today : dateOf(client.createdAt!),
    );
    final style = Theme.of(context).textTheme.titleMedium;
    void open() => context.push(Routes.referrals);
    return HomeSection(
      title: TechStrings.referrals,
      children: [
        ListTile(
          title: const Text('Clientes novos este mês'),
          subtitle: newClients == 0
              ? null
              : Text(recommended == 1 ? '1 veio recomendado' : '$recommended vieram recomendados'),
          trailing: Text('$newClients', style: style),
          onTap: open,
        ),
        if (top != null)
          ListTile(
            title: Text('Quem mais recomendou em ${today.year}'),
            subtitle: PrivateText(
              clients.find(top.clientId)?.value.name ?? TechStrings.deletedClient,
              isHidden: ref.watch(hideAmountsProvider),
            ),
            trailing: Text('${top.clients}', style: style),
            onTap: open,
          ),
      ],
    );
  }
}
