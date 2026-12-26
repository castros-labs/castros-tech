import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'providers.dart';

/// Bottom navigation (docs/06-screens.md). "Hoje" and "Stock" join it with their slices.
class AppShell extends ConsumerWidget {
  const AppShell(this.navigation, {super.key});

  final StatefulNavigationShell navigation;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(writeErrorsProvider, (_, error) {
      if (error.hasValue) showMessage(context, CoreStrings.writeRefused);
    });
    // The bench is the first screen; clients and devices also have to be on the phone before they are
    // needed without a connection.
    ref
      ..listen(clientsProvider, (_, _) {})
      ..listen(devicesProvider, (_, _) {})
      ..listen(numberingProvider, (_, _) {});
    return Scaffold(
      body: navigation,
      bottomNavigationBar: NavigationBar(
        selectedIndex: navigation.currentIndex,
        onDestinationSelected: (index) => navigation.goBranch(index, initialLocation: index == navigation.currentIndex),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.build_outlined), selectedIcon: Icon(Icons.build), label: 'Bancada'),
          NavigationDestination(icon: Icon(Icons.people_outline), selectedIcon: Icon(Icons.people), label: 'Clientes'),
          NavigationDestination(icon: Icon(Icons.menu), label: 'Mais'),
        ],
      ),
    );
  }
}
