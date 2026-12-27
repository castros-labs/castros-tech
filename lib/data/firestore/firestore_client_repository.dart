import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/store.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../../application/clients/client_repository.dart';
import 'tech_store.dart';

/// `tech/main/clients`.
class FirestoreClientRepository implements ClientRepository {
  const FirestoreClientRepository(this._store);

  final TechStore _store;

  CollectionReference<Map<String, dynamic>> get _clients => _store.collection('clients');
  CollectionReference<Map<String, dynamic>> get _devices => _store.collection('devices');

  @override
  Stream<DocList<TechClient>> watchClients() => _store.watchCached(
    _clients,
    TechClient.fromJson,
    (a, b) => a.value.nameNormalized.compareTo(b.value.nameNormalized),
  );

  @override
  String newId() => _clients.doc().id;

  @override
  void create(String id, TechClient client) =>
      _store.commit((batch) => batch.set(_clients.doc(id), forCreate(TechStore.withTimestamps(_checked(client)))));

  @override
  void update(Doc<TechClient> before, TechClient after) =>
      _store.commitChanges(_clients.doc(before.id), before.value.toJson(), _checked(after));

  @override
  Future<bool> hasWorkOrders(String id) =>
      _store.anyOnServer([_store.collection('workOrders').where('clientId', isEqualTo: id)]);

  @override
  Future<bool> recommendedOthers(String id) =>
      _store.anyOnServer([_clients.where('referral.answer.referredByClientId', isEqualTo: id)]);

  @override
  Future<void> delete(String id) async {
    final devices = await _store.fromServer(_devices.where('clientId', isEqualTo: id));
    _store.commit((batch) {
      _store.deleteForGood(batch, [for (final device in devices.docs) device.reference, _clients.doc(id)]);
      _store.audit(batch, _clients.doc(id), 'Cliente sem WO apagado (equipamentos: ${devices.size})');
    }, wasApplied: () => _store.isGone(_clients.doc(id)));
  }

  static Map<String, Object?> _checked(TechClient client) => TechClient.fromJson(client.toJson()).toJson();
}
