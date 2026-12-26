import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text(CoreStrings.settings)),
    body: ListView(children: const [_SecuritySection(), CoreSettingsSection()]),
  );
}

/// Both are optional and start off (RF-TECH-59, 60).
class _SecuritySection extends ConsumerWidget {
  const _SecuritySection();

  /// Turning it on proves first that this phone can open it again.
  Future<void> _setLock(BuildContext context, WidgetRef ref, {required bool enabled}) async {
    if (enabled) {
      final (:ok, :error) = await DeviceLock.ask(reason: 'Confirme que consegue desbloquear a app neste telemóvel');
      if (!ok) {
        if (error != null && context.mounted) showMessage(context, error);
        return;
      }
    }
    if (!context.mounted) return;
    _set(ref, (security) => security.copyWith(biometricLock: enabled));
  }

  void _set(WidgetRef ref, TechSecurity Function(TechSecurity security) change) =>
      ref.read(securityProvider.notifier).set(change(ref.read(securityProvider)));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final security = ref.watch(securityProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Text('Segurança', style: Theme.of(context).textTheme.titleMedium),
        ),
        SwitchListTile(
          title: const Text('Pedir impressão digital ou PIN'),
          subtitle: const Text('Ao abrir a app e depois de 2 minutos fora dela.'),
          value: security.biometricLock,
          onChanged: (enabled) => _setLock(context, ref, enabled: enabled),
        ),
        SwitchListTile(
          title: const Text('Bloquear capturas de ecrã'),
          subtitle: const Text('Também esconde a app na lista de apps recentes.'),
          value: security.flagSecure,
          onChanged: (enabled) => _set(ref, (security) => security.copyWith(flagSecure: enabled)),
        ),
      ],
    );
  }
}
