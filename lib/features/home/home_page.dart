import 'package:castros_core/castros_core.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// The workbench ("Bancada") and "Hoje" arrive in R2; for now a placeholder.
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Castro's Tech"),
        actions: [
          IconButton(
            tooltip: CoreStrings.settings,
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.push('/definicoes'),
          ),
        ],
      ),
      body: const ComingSoon(
        title: 'Bancada',
        release: 'R2',
        description: 'Ordens de reparação, clientes, peças, stock e pagamentos.',
      ),
    );
  }
}
