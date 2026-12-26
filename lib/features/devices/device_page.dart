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
import '../../domain/devices/unlock_pattern.dart';
import 'pattern_grid.dart';

/// A device and its unlock code (RF-TECH-04, 74…77).
class DevicePage extends ConsumerStatefulWidget {
  const DevicePage(this.id, {super.key});

  final String id;

  @override
  ConsumerState<DevicePage> createState() => _DevicePageState();
}

class _DevicePageState extends ConsumerState<DevicePage> {
  bool _deleting = false;

  Future<void> _delete(TechDevice device) async {
    final confirmed = await confirm(
      context,
      title: 'Eliminar ${TechStrings.deviceName(device)}?',
      body: [
        if (device.unlockCode != null) 'O código de desbloqueio também é eliminado.',
        'Não é possível desfazer.',
      ].join(' '),
      action: TechStrings.delete,
    );
    if (!confirmed || !mounted) return;
    setState(() => _deleting = true);
    final deleted = await attempt(context, () => ref.read(deviceActionsProvider).delete(widget.id));
    if (!mounted) return;
    if (deleted) {
      showMessage(context, 'Equipamento eliminado');
      context.pop();
    } else {
      setState(() => _deleting = false);
    }
  }

  @override
  Widget build(BuildContext context) => AsyncDocs(
    value: ref.watch(devicesProvider),
    builder: (context, devices) {
      final device = devices.find(widget.id);
      if (device == null) return const MissingPage('Este equipamento já não existe.');
      final TechDevice(:category, :clientId, :serialOrImei, :notes, :unlockCode) = device.value;
      final client = ref.watch(clientsProvider).value?.find(clientId);
      return Scaffold(
        appBar: AppBar(
          title: Text(TechStrings.deviceName(device.value)),
          actions: [
            if (device.pending) const PendingIcon(),
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              tooltip: TechStrings.edit,
              onPressed: () => context.push(Routes.editDevice(device.id)),
            ),
            PopupMenuButton<void>(
              enabled: !_deleting,
              itemBuilder: (context) => [
                PopupMenuItem(onTap: () => unawaited(_delete(device.value)), child: const Text('Eliminar equipamento')),
              ],
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            if (_deleting) const LinearProgressIndicator(),
            ListTile(leading: Icon(deviceIcon(category)), title: Text(TechStrings.categories[category]!)),
            if (client != null) ListTile(leading: const Icon(Icons.person_outline), title: Text(client.value.name)),
            if (serialOrImei != null)
              ListTile(
                leading: const Icon(Icons.tag),
                title: Text(serialOrImei),
                subtitle: const Text('N.º de série ou IMEI'),
              ),
            if (notes != null) ListTile(leading: const Icon(Icons.notes), title: Text(notes)),
            const Divider(),
            // A new code starts hidden, whoever changed it.
            _UnlockCode(key: ValueKey((unlockCode?.value, unlockCode?.updatedAt)), device: device),
          ],
        ),
      );
    },
  );
}

/// Hidden until "Mostrar". Leaving the page or the app hides it again (RF-TECH-76). It is plain text
/// on purpose: it cannot be selected or copied.
class _UnlockCode extends ConsumerStatefulWidget {
  const _UnlockCode({super.key, required this.device});

  final Doc<TechDevice> device;

  @override
  ConsumerState<_UnlockCode> createState() => _UnlockCodeState();
}

class _UnlockCodeState extends ConsumerState<_UnlockCode> {
  late final AppLifecycleListener _lifecycle = AppLifecycleListener(onHide: _hide);
  bool _isShown = false;

  @override
  void initState() {
    super.initState();
    _lifecycle;
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _hide() {
    if (_isShown) setState(() => _isShown = false);
  }

  void _change() {
    _hide();
    unawaited(context.push(Routes.unlockCode(widget.device.id)));
  }

  Future<void> _remove() async {
    final confirmed = await confirm(
      context,
      title: 'Apagar o código?',
      body: 'O equipamento fica sem código de desbloqueio. Não é possível desfazer.',
      action: 'Apagar',
    );
    if (confirmed) ref.read(deviceActionsProvider).removeCode(widget.device);
  }

  @override
  Widget build(BuildContext context) {
    final code = widget.device.value.unlockCode;
    if (code == null) {
      return ListTile(
        leading: const Icon(Icons.lock_open_outlined),
        title: const Text('Sem código de desbloqueio'),
        trailing: TextButton(onPressed: _change, child: const Text('Adicionar')),
      );
    }
    final pattern = code.type == TechUnlockCodeType.pattern ? UnlockPattern.decode(code.value) : const <int>[];
    final updated = code.updatedAt.toLocal();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          leading: const Icon(Icons.lock_outline),
          title: _isShown && pattern.isEmpty
              ? Text(code.value, style: Theme.of(context).textTheme.titleLarge)
              : Text(
                  _isShown ? 'Código de desbloqueio' : '••••••',
                  semanticsLabel: _isShown ? null : 'Código escondido',
                ),
          subtitle: Text(
            '${TechStrings.codeTypes[code.type]} · guardado a '
            '${PtFormat.date(LisbonDate(updated.year, updated.month, updated.day))}',
          ),
          trailing: TextButton(
            onPressed: () => setState(() => _isShown = !_isShown),
            child: Text(_isShown ? 'Ocultar' : 'Mostrar'),
          ),
        ),
        if (_isShown && pattern.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Center(child: PatternGrid(path: pattern)),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(
            spacing: 8,
            children: [
              TextButton(onPressed: _change, child: const Text('Alterar')),
              TextButton(onPressed: _remove, child: const Text('Apagar')),
            ],
          ),
        ),
      ],
    );
  }
}
