import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/store.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../../application/settings/settings_repository.dart';
import 'tech_store.dart';

/// `tech/main`.
class FirestoreSettingsRepository implements SettingsRepository {
  const FirestoreSettingsRepository(this._store);

  final TechStore _store;

  @override
  Stream<TechSettings> watchSettings() => _store.main
      .snapshots(includeMetadataChanges: true)
      // Offline, "it is not on this phone" does not say that there are no settings.
      .where((snapshot) => snapshot.exists || !snapshot.metadata.isFromCache)
      .map((snapshot) {
        // The document may not exist yet, or have been created without its version.
        final json = {'schemaVersion': 1, ...toContractJson(snapshot.data() ?? const {})};
        // The time of a delete reads as null until the server confirms it.
        if (json['lastDeletionAt'] == null) json.remove('lastDeletionAt');
        return TechSettings.fromJson(json);
      });

  @override
  void setSecurity(TechSecurity security) => _store.commit((batch) {
    batch.set(_store.main, {
      'schemaVersion': 1,
      'security': security.toJson(),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    _store.audit(
      batch,
      _store.main,
      'Tech: impressão digital ${_state(security.biometricLock)}, proteção contra capturas ${_state(security.flagSecure)}',
      action: 'securitySetting',
    );
  });

  @override
  void setPricing(TechPricing pricing) => _store.commit(
    (batch) => batch.set(_store.main, {
      'schemaVersion': 1,
      'pricing': TechPricing.fromJson(pricing.toJson()).toJson(),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true)),
  );

  static String _state(bool isOn) => isOn ? 'ligada' : 'desligada';
}
