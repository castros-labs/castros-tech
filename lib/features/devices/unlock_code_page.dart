import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/strings.dart';
import '../../app/widgets/missing_page.dart';
import '../../app/widgets/unlock_code_fields.dart';

/// Sets the unlock code of a device (RF-TECH-74), from its page or from a work order.
class UnlockCodePage extends ConsumerStatefulWidget {
  const UnlockCodePage(this.deviceId, {super.key, this.workOrderId});

  final String deviceId;
  final String? workOrderId;

  @override
  ConsumerState<UnlockCodePage> createState() => _UnlockCodePageState();
}

class _UnlockCodePageState extends ConsumerState<UnlockCodePage> {
  final _fields = GlobalKey<UnlockCodeFieldsState>();

  @override
  Widget build(BuildContext context) => AsyncDocs(
    value: ref.watch(devicesProvider),
    builder: (context, devices) {
      final device = devices.find(widget.deviceId);
      if (device == null) return const MissingPage('Este equipamento já não existe.');
      return FormScaffold(
        title: 'Código de desbloqueio',
        action: TechStrings.save,
        onAction: () {
          final code = _fields.currentState!.validated();
          if (code == null) return;
          ref.read(deviceActionsProvider).setCode(device, code, workOrderId: widget.workOrderId);
          context.pop();
        },
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: UnlockCodeFields(key: _fields),
        ),
      );
    },
  );
}
