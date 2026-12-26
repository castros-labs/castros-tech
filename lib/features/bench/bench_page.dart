import 'package:castros_core/castros_core.dart';
import 'package:material_ui/material_ui.dart';

/// The workbench: work orders by state. Arrives with the next slice of R2.
class BenchPage extends StatelessWidget {
  const BenchPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Bancada')),
    body: const ComingSoon(
      title: 'Bancada',
      release: 'R2',
      description: 'As reparações chegam na próxima versão. Para já, registe os clientes e os equipamentos.',
    ),
  );
}
