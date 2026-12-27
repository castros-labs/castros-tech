import 'dart:async';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/routes.dart';
import '../../app/widgets/missing_page.dart';
import '../../application/workorders/intake_actions.dart';
import '../../domain/workorders/work_order_rules.dart';
import 'client_step.dart';
import 'code_step.dart';
import 'device_step.dart';
import 'problem_step.dart';

/// "Nova WO": client → device → unlock code → problem (RF-TECH-06, 74, 75). Nothing is written until
/// the last step.
class IntakePage extends ConsumerWidget {
  const IntakePage({super.key, this.clientId, this.deviceId});

  /// Known when it starts from the page of a client or a device: those steps are skipped.
  final String? clientId;
  final String? deviceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) => AsyncDocs(
    value: ref.watch(clientsProvider),
    builder: (context, clients) => AsyncDocs(
      value: ref.watch(devicesProvider),
      builder: (context, devices) {
        final device = devices.find(deviceId);
        if (deviceId != null && device == null) return const MissingPage('Este equipamento já não existe.');
        final ownerId = device?.value.clientId ?? clientId;
        final client = clients.find(ownerId);
        if (ownerId != null && client == null) return const MissingPage('Este cliente já não existe.');
        return _Intake(clients: clients, devices: devices, client: client, device: device);
      },
    ),
  );
}

enum _Step { client, device, code, problem }

class _Intake extends ConsumerStatefulWidget {
  const _Intake({required this.clients, required this.devices, required this.client, required this.device});

  final DocList<TechClient> clients;
  final DocList<TechDevice> devices;
  final Doc<TechClient>? client;
  final Doc<TechDevice>? device;

  @override
  ConsumerState<_Intake> createState() => _IntakeState();
}

class _IntakeState extends ConsumerState<_Intake> {
  late IntakeClient? _client = switch (widget.client) {
    final client? => ExistingClient(client),
    null => null,
  };
  late IntakeDevice? _device = switch (widget.device) {
    final device? => ExistingDevice(device),
    null => null,
  };
  late final _Step _first = _device != null
      ? _Step.code
      : _client != null
      ? _Step.device
      : _Step.client;
  late _Step _step = _first;

  /// Steps already opened: they stay as they were when the owner goes back.
  late final _opened = {_first};
  CodeAnswer _code = (code: const NoCode(), note: null);
  bool _isDone = false;

  void _go(_Step step) {
    FocusScope.of(context).unfocus();
    setState(() {
      _step = step;
      _opened.add(step);
    });
  }

  String? get _clientId => switch (_client) {
    ExistingClient(:final client) => client.id,
    _ => null,
  };
  Doc<TechDevice>? get _existingDevice => switch (_device) {
    ExistingDevice(:final device) => device,
    _ => null,
  };

  void _setClient(IntakeClient client) {
    final isOther = client is! ExistingClient || client.client.id != _clientId;
    _client = client;
    if (isOther) {
      _device = null;
      _opened.removeAll([_Step.device, _Step.code]);
    }
    _go(_Step.device);
  }

  void _setDevice(IntakeDevice device) {
    final isOther = device is! ExistingDevice || device.device.id != _existingDevice?.id;
    _device = device;
    if (isOther) _opened.remove(_Step.code);
    _go(_Step.code);
  }

  void _setCode(CodeAnswer answer) {
    _code = answer;
    _go(_Step.problem);
  }

  void _create(ProblemAnswer answer) {
    if (_isDone) return;
    _isDone = true;
    final id = ref.read(intakeActionsProvider).create((
      client: _client!,
      device: _device!,
      code: _code.code,
      note: _code.note,
      problem: answer.problem,
      damage: answer.damage,
      receivedOn: answer.receivedOn,
      hasWarranty: answer.hasWarranty,
      warrantyDays: answer.warrantyDays,
    ));
    // Going back from the last step leads to the work order.
    context
      ..pushReplacement(Routes.workOrder(id))
      ..push(Routes.afterIntake(id));
  }

  Future<void> _back(bool didPop) async {
    if (didPop) return;
    if (_step != _first) {
      _go(_Step.values[_step.index - 1]);
      return;
    }
    final leave = await confirm(
      context,
      title: 'Desistir da receção?',
      body: 'Nada do que preencheu fica gravado.',
      action: 'Desistir',
      dismiss: 'Continuar',
    );
    if (leave && mounted) context.pop();
  }

  Widget _build(_Step step) {
    final title = 'Passo ${step.index - _first.index + 1} de ${_Step.values.length - _first.index}';
    final device = _existingDevice;
    return switch (step) {
      _Step.client => ClientStep(title: title, clients: widget.clients, onDone: _setClient),
      _Step.device => DeviceStep(
        key: ValueKey(('device', _clientId)),
        title: title,
        devices: [if (_clientId != null) ...widget.devices.docs.where((device) => device.value.clientId == _clientId)],
        onDone: _setDevice,
      ),
      _Step.code => CodeStep(
        key: ValueKey(('code', device?.id)),
        title: title,
        // As it is now: it can change on another device meanwhile.
        stored: device == null ? null : (widget.devices.find(device.id) ?? device).value.unlockCode,
        warranty: device == null
            ? null
            : WorkOrderRules.possibleWarranty(
                ref.watch(workOrdersProvider).value?.docs ?? const <Doc<TechWorkOrder>>[],
                (order) => order.value,
                device.id,
                today(),
              ),
        onOpenWarranty: (id) => context.pushReplacement(Routes.workOrder(id)),
        onDone: _setCode,
      ),
      _Step.problem => ProblemStep(title: title, onDone: _create),
    };
  }

  @override
  Widget build(BuildContext context) => PopScope(
    // The first step alone has nothing to lose.
    canPop: _step == _first && _opened.length == 1,
    onPopInvokedWithResult: (didPop, _) => unawaited(_back(didPop)),
    child: IndexedStack(
      index: _step.index,
      sizing: StackFit.expand,
      children: [
        for (final step in _Step.values)
          _opened.contains(step) ? TickerMode(enabled: step == _step, child: _build(step)) : const SizedBox.shrink(),
      ],
    ),
  );
}
