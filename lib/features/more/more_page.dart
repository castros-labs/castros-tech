import 'package:castros_core/castros_core.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../app/strings.dart';

class MorePage extends StatelessWidget {
  const MorePage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Mais')),
    body: ListView(
      children: [
        ListTile(
          leading: const Icon(Icons.bar_chart_outlined),
          title: const Text('Lucro'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push(Routes.profit),
        ),
        ListTile(
          leading: const Icon(Icons.record_voice_over_outlined),
          title: const Text(TechStrings.referrals),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push(Routes.referrals),
        ),
        ListTile(
          leading: const Icon(Icons.handyman_outlined),
          title: const Text(TechStrings.overheads),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push(Routes.overheads),
        ),
        ListTile(
          leading: const Icon(Icons.sell_outlined),
          title: const Text('Preços de referência'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push(Routes.priceBook),
        ),
        ListTile(
          leading: const Icon(Icons.local_shipping_outlined),
          title: const Text('Fornecedores'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push(Routes.suppliers),
        ),
        ListTile(
          leading: const Icon(Icons.assignment_late_outlined),
          title: const Text(TechStrings.claims),
          subtitle: const Text('Peças com defeito, junto do fornecedor'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push(Routes.claims),
        ),
        ListTile(
          leading: const Icon(Icons.settings_outlined),
          title: const Text(CoreStrings.settings),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push(Routes.settings),
        ),
      ],
    ),
  );
}
