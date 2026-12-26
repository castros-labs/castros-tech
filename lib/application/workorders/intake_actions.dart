import 'dart:math';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/doc.dart';

import '../../domain/workorders/work_order_rules.dart';
import '../clients/client_actions.dart';
import '../devices/device_actions.dart';
import 'work_order_repository.dart';

sealed class IntakeClient {
  const IntakeClient();
}

final class ExistingClient extends IntakeClient {
  const ExistingClient(this.client);
  final Doc<TechClient> client;
}

final class NewClient extends IntakeClient {
  const NewClient(this.draft, this.answer);
  final ClientDraft draft;
  final TechReferralAnswer answer;
}

sealed class IntakeDevice {
  const IntakeDevice();
}

final class ExistingDevice extends IntakeDevice {
  const ExistingDevice(this.device);
  final Doc<TechDevice> device;
}

final class NewDevice extends IntakeDevice {
  const NewDevice(this.draft);
  final DeviceDraft draft;
}

/// The answer about the unlock code (RF-TECH-74, 75).
sealed class IntakeCode {
  const IntakeCode();
}

/// "Sem código", or nothing was asked.
final class NoCode extends IntakeCode {
  const NoCode();
}

final class KeepCode extends IntakeCode {
  const KeepCode();
}

final class RemoveCode extends IntakeCode {
  const RemoveCode();
}

final class SetCode extends IntakeCode {
  const SetCode(this.code);
  final UnlockCodeDraft code;
}

typedef IntakeDraft = ({
  IntakeClient client,
  IntakeDevice device,
  IntakeCode code,
  String problem,
  String damage,
  LisbonDate receivedOn,
  bool hasWarranty,
  int warrantyDays,

  /// Kept in the history: the answer about the code on a possible warranty.
  String? note,
});

/// The intake of a device: client, device, unlock code and work order in one write (RF-TECH-06, 07).
final class IntakeActions {
  IntakeActions(this._repository, this._now);

  static const _alphabet = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ';

  final WorkOrderRepository _repository;
  final DateTime Function() _now;
  final _random = Random();

  /// Id of the new work order.
  String create(IntakeDraft draft) {
    final at = _now();
    final ids = _repository.newIds();
    final (clientId, client, isNewClient) = switch (draft.client) {
      ExistingClient(client: final doc) => (doc.id, doc.value, false),
      NewClient(draft: final fields, :final answer) => (
        ids.clientId,
        ClientActions.build(fields, answer, at: at),
        true,
      ),
    };
    final (deviceId, before, device) = switch (draft.device) {
      ExistingDevice(device: final doc) => (doc.id, doc, doc.value),
      NewDevice(draft: final fields) => (ids.deviceId, null, DeviceActions.build(clientId, fields)),
    };
    final after = switch (draft.code) {
      NoCode() => device,
      KeepCode() => device.copyWith(
        unlockCode: device.unlockCode?.copyWith(updatedAt: at, updatedInWo: ids.orderId),
      ),
      RemoveCode() => device.copyWith(unlockCode: null),
      SetCode(:final code) => device.copyWith(
        unlockCode: TechUnlockCode(type: code.type, value: code.value, updatedAt: at, updatedInWo: ids.orderId),
      ),
    };
    final damage = draft.damage.trim();
    _repository.create((
      newClient: isNewClient ? (id: clientId, client: client) : null,
      newDevice: before == null ? (id: deviceId, device: after) : null,
      changedDevice: before != null && draft.code is! NoCode ? (before: before, after: after) : null,
      order: (
        id: ids.orderId,
        order: TechWorkOrder(
          woNumber: null,
          provisionalNumber: 'WO-TMP-${[for (var i = 0; i < 4; i++) _alphabet[_random.nextInt(36)]].join()}',
          numberStatus: TechNumberStatus.provisional,
          clientId: clientId,
          deviceId: deviceId,
          clientSnapshot: TechClientSnapshot(name: client.name, phoneE164: client.phoneE164),
          deviceSnapshot: TechDeviceSnapshot(
            category: device.category,
            brand: device.brand,
            model: device.model,
            serialOrImei: device.serialOrImei,
          ),
          status: WoStatus.received,
          statusHistory: [TechStatusChange(status: WoStatus.received, at: at, note: draft.note)],
          lastStatusChangeAt: at,
          receivedOn: draft.receivedOn,
          reportedProblem: draft.problem.trim(),
          visibleDamage: damage.isEmpty ? null : damage,
          repairWarranty: TechRepairWarranty(enabled: draft.hasWarranty, days: draft.warrantyDays),
          warrantyReopenCount: 0,
          partsCostCents: Money.zero,
          partsClientCents: Money.zero,
          shippingCostCents: Money.zero,
          payment: const TechPaymentState(
            status: TechPaymentStatus.unpaid,
            paidCents: Money.zero,
            depositCents: Money.zero,
          ),
          photoCount: 0,
          schemaVersion: 1,
        ),
      ),
    ));
    return ids.orderId;
  }
}
