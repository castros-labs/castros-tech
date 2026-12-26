import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/doc.dart';

import '../../domain/refusal.dart';
import 'device_repository.dart';

/// Fields of the form. Empty text is "not given".
typedef DeviceDraft = ({DeviceCategory category, String brand, String model, String serialOrImei, String notes});

/// Use cases of the devices (RF-TECH-04, 74…77). A refused change throws [RefusedException].
final class DeviceActions {
  const DeviceActions(this._repository, this._now);

  final DeviceRepository _repository;
  final DateTime Function() _now;

  /// Id of the new device.
  String create(String clientId, DeviceDraft draft) {
    final id = _repository.newId();
    _repository.create(id, _filled(TechDevice(clientId: clientId, category: draft.category, schemaVersion: 1), draft));
    return id;
  }

  void update(Doc<TechDevice> before, DeviceDraft draft) => _repository.update(before, _filled(before.value, draft));

  static TechDevice _filled(TechDevice device, DeviceDraft draft) => device.copyWith(
    category: draft.category,
    brand: _text(draft.brand),
    model: _text(draft.model),
    serialOrImei: _text(draft.serialOrImei),
    notes: _text(draft.notes),
  );

  void setCode(Doc<TechDevice> device, TechUnlockCodeType type, String value) => _repository.update(
    device,
    device.value.copyWith(
      unlockCode: TechUnlockCode(type: type, value: value, updatedAt: _now()),
    ),
  );

  void removeCode(Doc<TechDevice> device) => _repository.update(device, device.value.copyWith(unlockCode: null));

  /// Only one that never had a work order.
  Future<void> delete(String id) async {
    if (await _repository.hasWorkOrders(id)) throw const RefusedException(Refusal.deviceHasWorkOrders);
    _repository.delete(id);
  }

  static String? _text(String text) => text.trim().isEmpty ? null : text.trim().replaceAll(RegExp(' +'), ' ');
}
