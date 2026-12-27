import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/routes.dart';
import '../../app/strings.dart';
import '../../app/widgets/quote_views.dart';
import '../../app/widgets/section_title.dart';
import '../../domain/clients/referral_stats.dart';

/// Who recommends and where the clients come from (RF-TECH-89), since the beginning. Only for the
/// owner.
class ReferralsPage extends ConsumerWidget {
  const ReferralsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text(TechStrings.referrals)),
    body: AsyncDocs(
      value: ref.watch(clientsProvider),
      builder: (context, clients) => AsyncDocs(
        value: ref.watch(workOrdersProvider),
        builder: (context, orders) {
          final ranking = ReferralStats.ranking(clients.docs, orders.docs);
          final bySource = ReferralStats.bySource(clients.docs);
          final share = ReferralStats.wordOfMouthShare(bySource);
          return ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              InvalidNotice(clients.invalid + orders.invalid),
              const SectionTitle('Quem recomendou'),
              if (ranking.isEmpty) const ListTile(title: Text('Ainda nenhum cliente recomendou outro.')),
              for (final referrer in ranking)
                _ReferrerTile(referrer, name: clients.find(referrer.clientId)?.value.name),
              if (bySource.isNotEmpty) ...[
                const SectionTitle('De onde vieram os clientes'),
                for (final MapEntry(key: source, value: count) in bySource.entries)
                  AmountRow(TechStrings.referralSources[source]!, '$count'),
                if (share != null) ...[
                  const Divider(),
                  AmountRow('Boca a boca', TechStrings.percent(share), isStrong: true),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: Text('Vieram por um cliente ou por outra pessoa. Só conta quem indicou a origem.'),
                  ),
                ],
              ],
            ],
          );
        },
      ),
    ),
  );
}

class _ReferrerTile extends StatelessWidget {
  const _ReferrerTile(this.referrer, {required this.name});

  final Referrer referrer;

  /// Null when the client was deleted.
  final String? name;

  @override
  Widget build(BuildContext context) {
    final (:clientId, :clients, :delivered, :revenue, :profit) = referrer;
    return ListTile(
      title: Text(name ?? TechStrings.deletedClient),
      subtitle: Text(
        [
          '${clients == 1 ? '1 cliente' : '$clients clientes'} · ${delivered == 1 ? '1 entregue' : '$delivered entregues'}',
          if (delivered > 0) 'Faturação ${PtFormat.money(revenue)} · lucro ${PtFormat.money(profit)}',
        ].join('\n'),
      ),
      trailing: name == null ? null : const Icon(Icons.chevron_right),
      onTap: name == null ? null : () => context.push(Routes.client(clientId)),
    );
  }
}
