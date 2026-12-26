import 'package:castros_core/castros_core.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';

class MorePage extends StatelessWidget {
  const MorePage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Mais')),
    body: ListView(
      children: [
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
          leading: const Icon(Icons.settings_outlined),
          title: const Text(CoreStrings.settings),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push(Routes.settings),
        ),
      ],
    ),
  );
}
