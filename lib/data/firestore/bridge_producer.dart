import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/store.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/bridge/bridge_rules.dart';
import 'tech_store.dart';

/// `bridge/main/events`: written here, confirmed in castros-finance, never deleted (RF-TECH-31).
class BridgeProducer {
  const BridgeProducer(this._store);

  final TechStore _store;

  CollectionReference<Map<String, dynamic>> get _events =>
      _store.db.collection('bridge').doc('main').collection('events');

  DocumentReference<Map<String, dynamic>> document(String eventId) => _events.doc(eventId);

  Stream<DocList<BridgeEvent>> watch(String woId) => _store.watch(
    _events.where('reference.woId', isEqualTo: woId),
    BridgeEvent.fromJson,
    (a, b) => a.id.compareTo(b.id),
  );

  Stream<DocList<BridgeEvent>> watchExpense(String expenseId) => _store.watch(
    _events.where('reference.expenseId', isEqualTo: expenseId),
    BridgeEvent.fromJson,
    (a, b) => a.id.compareTo(b.id),
  );

  /// Null when it does not exist or breaks its contract.
  BridgeEvent? read(DocumentSnapshot<Map<String, dynamic>> snapshot) =>
      _store.read(snapshot, BridgeEvent.fromJson)?.value;

  /// An event that exists only gets its new values: the rules refuse them after Finance confirmed it,
  /// and with them everything written together.
  void addToBatch(WriteBatch batch, BridgeWrite write) {
    final document = this.document(write.event.eventId);
    if (write.kind == BridgeWriteKind.same) {
      batch.update(document, _changed(write.event));
    } else {
      batch.set(document, _new(write.event));
    }
  }

  void addToTransaction(Transaction transaction, BridgeWrite write) =>
      transaction.set(document(write.event.eventId), _new(write.event));

  /// Events that castros-finance already dealt with: each reversal is audited, and never says of what.
  void reverse(Transaction transaction, Iterable<BridgeWrite> writes) {
    for (final write in writes) {
      addToTransaction(transaction, write);
      if (write.kind != BridgeWriteKind.reversal) continue;
      transaction.set(
        _store.newAuditEntry,
        _store.auditEntry(
          document(write.event.eventId),
          'Estorno de um movimento que a Finance já tratou',
          action: 'bridgeReversal',
        ),
      );
    }
  }

  void updateInTransaction(Transaction transaction, BridgeWrite write) =>
      transaction.update(document(write.event.eventId), _changed(write.event));

  static Map<String, Object?> _new(BridgeEvent event) => forCreate(_checked(event));

  static Map<String, Object?> _changed(BridgeEvent event) => {
    ..._checked(event),
    'updatedAt': FieldValue.serverTimestamp(),
  };

  static Map<String, Object?> _checked(BridgeEvent event) =>
      TechStore.withTimestamps(BridgeEvent.fromJson(event.toJson()).toJson());
}
