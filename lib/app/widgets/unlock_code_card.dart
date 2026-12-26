import 'dart:async';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/devices/unlock_pattern.dart';
import '../providers.dart';
import '../routes.dart';
import 'pattern_grid.dart';
import 'stored_code.dart';

/// Hidden until "Mostrar". Leaving the page or the app hides it again (RF-TECH-76). It is plain text
/// on purpose: it cannot be selected or copied.
class UnlockCodeCard extends ConsumerStatefulWidget {
  const UnlockCodeCard({super.key, required this.device, this.workOrderId});

  final Doc<TechDevice> device;

  /// Where it is changed from.
  final String? workOrderId;

  @override
  ConsumerState<UnlockCodeCard> createState() => _UnlockCodeCardState();
}

class _UnlockCodeCardState extends ConsumerState<UnlockCodeCard> {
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
    unawaited(context.push(Routes.unlockCode(widget.device.id, workOrderId: widget.workOrderId)));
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
          subtitle: Text(codeDescription(ref, code)),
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
