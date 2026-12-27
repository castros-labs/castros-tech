import 'dart:async';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/routes.dart';
import '../../app/strings.dart';
import '../../app/widgets/feedback.dart';
import '../../app/widgets/section_title.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text(CoreStrings.settings)),
    body: ListView(children: const [_NumberingSection(), _VideosSwitch(), _SecuritySection(), CoreSettingsSection()]),
  );
}

/// The first number can be chosen once, before any work order has one (RF-TECH-07).
class _NumberingSection extends ConsumerWidget {
  const _NumberingSection();

  static String _number(int number) => 'WO-${'$number'.padLeft(4, '0')}';

  Future<void> _choose(BuildContext context, WidgetRef ref) async {
    final number = await showDialog<int>(context: context, builder: (context) => const _FirstNumberDialog());
    if (number == null || !context.mounted) return;
    await attempt(context, () => ref.read(workOrderActionsProvider).setFirstNumber(number));
    ref.invalidate(nextNumberProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final next = ref.watch(nextNumberProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Reparações'),
        switch (next) {
          AsyncData(value: final number?) => ListTile(title: const Text('Próxima WO'), subtitle: Text(_number(number))),
          AsyncData() => ListTile(
            title: const Text('Número da primeira WO'),
            subtitle: Text('${_number(1)}. Só pode ser escolhido antes da primeira reparação.'),
            trailing: TextButton(onPressed: () => _choose(context, ref), child: const Text('Escolher')),
          ),
          AsyncError() => ListTile(
            title: const Text('Próxima WO'),
            subtitle: const Text('Sem ligação.'),
            trailing: TextButton(
              onPressed: () => ref.invalidate(nextNumberProvider),
              child: const Text('Tentar novamente'),
            ),
          ),
          _ => const ListTile(title: Text('Próxima WO'), subtitle: Text(CoreStrings.loading)),
        },
        ListTile(
          title: const Text('Orçamentos'),
          subtitle: const Text('Lojas de referência, mão de obra e margens'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push(Routes.pricing),
        ),
        ListTile(
          title: const Text('Origens de dinheiro'),
          subtitle: const Text('Onde entra cada método de pagamento'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push(Routes.funding),
        ),
        ListTile(
          title: const Text('Avisos'),
          subtitle: const Text('Prazos e notificações no telemóvel'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push(Routes.alerts),
        ),
        ListTile(
          title: const Text('Documentos'),
          subtitle: const Text('Contacto e condições dos PDFs para o cliente'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push(Routes.documents),
        ),
      ],
    );
  }
}

/// Of this phone (RF-HUB-40).
class _VideosSwitch extends ConsumerStatefulWidget {
  const _VideosSwitch();

  @override
  ConsumerState<_VideosSwitch> createState() => _VideosSwitchState();
}

class _VideosSwitchState extends ConsumerState<_VideosSwitch> {
  late bool _isOn = ref.read(driveUploadsProvider).videosWifiOnly;

  @override
  Widget build(BuildContext context) => SwitchListTile(
    title: const Text('Vídeos só em Wi-Fi'),
    subtitle: const Text('Os vídeos das reclamações esperam por Wi-Fi para seguirem para o Google Drive.'),
    value: _isOn,
    onChanged: (isOn) {
      setState(() => _isOn = isOn);
      unawaited(ref.read(driveUploadsProvider).setVideosWifiOnly(isOn: isOn));
    },
  );
}

class _FirstNumberDialog extends StatefulWidget {
  const _FirstNumberDialog();

  @override
  State<_FirstNumberDialog> createState() => _FirstNumberDialogState();
}

class _FirstNumberDialogState extends State<_FirstNumberDialog> {
  final _form = GlobalKey<FormState>();
  final _number = TextEditingController();

  @override
  void dispose() {
    _number.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Número da primeira WO'),
    scrollable: true,
    content: Form(
      key: _form,
      child: TextFormField(
        controller: _number,
        autofocus: true,
        maxLength: 6,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: const InputDecoration(
          labelText: 'Número',
          helperText: 'Por exemplo 120, para começar em WO-0120. Depois não pode ser alterado.',
          helperMaxLines: 3,
          counterText: '',
        ),
        validator: (text) => (int.tryParse(text ?? '') ?? 0) < 1 ? 'Indique um número a partir de 1.' : null,
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text(CoreStrings.cancel)),
      FilledButton(
        onPressed: () {
          if (_form.currentState!.validate()) Navigator.pop(context, int.parse(_number.text));
        },
        child: const Text(TechStrings.save),
      ),
    ],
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
