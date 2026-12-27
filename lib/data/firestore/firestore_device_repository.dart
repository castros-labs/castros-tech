import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/store.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../../application/devices/device_repository.dart';
import 'tech_store.dart';

/// `tech/main/devices`.
class FirestoreDeviceRepository implements DeviceRepository {
  const FirestoreDeviceRepository(this._store);

  final TechStore _store;

  CollectionReference<Map<String, dynamic>> get _devices => _store.collection('devices');

  @override
  Stream<DocList<TechDevice>> watchDevices() =>
      _store.watchCached(_devices, TechDevice.fromJson, (a, b) => _sortKey(a.value).compareTo(_sortKey(b.value)));

  static String _sortKey(TechDevice device) => normalizeText('${device.brand ?? ''} ${device.model ?? ''}');

  @override
  String newId() => _devices.doc().id;

  @override
  void create(String id, TechDevice device) =>
      _store.commit((batch) => batch.set(_devices.doc(id), forCreate(TechStore.withTimestamps(_checked(device)))));

  @override
  void update(Doc<TechDevice> before, TechDevice after) =>
      _store.commitChanges(_devices.doc(before.id), before.value.toJson(), _checked(after));

  @override
  Future<bool> hasWorkOrders(String id) =>
      _store.anyOnServer([_store.collection('workOrders').where('deviceId', isEqualTo: id)]);

  @override
  void delete(String id) => _store.commit((batch) {
    _store.deleteForGood(batch, [_devices.doc(id)]);
    _store.audit(batch, _devices.doc(id), 'Equipamento sem WO apagado');
  }, wasApplied: () => _store.isGone(_devices.doc(id)));

  static Map<String, Object?> _checked(TechDevice device) => TechDevice.fromJson(device.toJson()).toJson();
}
