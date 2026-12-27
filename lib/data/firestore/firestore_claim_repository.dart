import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/store.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../../application/claims/claim_repository.dart';
import '../../domain/bridge/bridge_rules.dart';
import '../../domain/claims/claim_rules.dart';
import '../../domain/parts/part_rules.dart';
import '../../domain/refusal.dart';
import '../../domain/stock/stock_rules.dart';
import 'bridge_producer.dart';
import 'stock_writer.dart';
import 'tech_store.dart';

/// `tech/main/claims`.
class FirestoreClaimRepository implements ClaimRepository {
  const FirestoreClaimRepository(this._store);

  /// Code of a change that the rules refused because castros-finance dealt with the event meanwhile.
  static const refused = 'claim-already-handled';

  /// They go together: two phones never leave the state of one with the day of the other.
  static const _stepFields = ['status', 'exceptionDecidedOn', 'resolvedOn'];

  final TechStore _store;

  BridgeProducer get _bridge => BridgeProducer(_store);
  StockWriter get _stock => StockWriter(_store);
  CollectionReference<Map<String, dynamic>> get _claims => _store.collection('claims');

  @override
  Stream<DocList<TechClaim>> watchClaims() =>
      _store.watchCached(_claims, TechClaim.fromJson, (a, b) => a.id.compareTo(b.id));

  @override
  String newFileId() => _claims.doc().id;

  @override
  void create(String partId, TechClaim claim, {required bool isAgain}) {
    final json = forCreate(TechStore.withTimestamps(_checked(claim)));
    // Opened on two phones without a connection: the videos of both stay.
    _store.commit((batch) => batch.set(_claims.doc(partId), json, isAgain ? null : SetOptions(merge: true)));
  }

  @override
  void update(Doc<TechClaim> before, TechClaim after, List<BridgeWrite> events) {
    final fields = _changed(before.value, after);
    _store.commit(
      (batch) {
        batch.update(_claims.doc(before.id), fields);
        for (final event in events) {
          _bridge.addToBatch(batch, event);
        }
      },
      refusedAs: events.isEmpty ? null : refused,
      // Sent again after a lost answer, when Finance had already confirmed the event.
      wasApplied: () => _isStored(before.id, after),
    );
  }

  Future<bool> _isStored(String id, TechClaim claim) async {
    try {
      final found = await _store.fromServer(_claims.where(FieldPath.documentId, isEqualTo: id));
      final stored = found.docs.isEmpty ? null : _store.read(found.docs.single, TechClaim.fromJson)?.value;
      return stored != null && ClaimRules.isSame(stored, claim);
    } on Exception {
      return false;
    }
  }

  @override
  Future<void> reverse(Doc<TechClaim> before, TechClaim after, List<BridgeWrite> events) =>
      _store.changeOnServer((transaction) async {
        final document = _claims.doc(before.id);
        final current = _store.read(await transaction.get(document), TechClaim.fromJson)?.value;
        // The answer to the last attempt was lost.
        if (current != null && ClaimRules.isSame(current, after)) return;
        if (current == null || !ClaimRules.isSame(current, before.value)) {
          throw const RefusedException(Refusal.claimChanged);
        }
        transaction.update(document, _changed(before.value, after));
        _bridge.reverse(transaction, events);
      });

  @override
  void replace(Doc<TechClaim> before, TechClaim after, {PartEdit? part, List<StockWrite> stock = const []}) {
    final fields = _changed(before.value, after);
    final partJson = part == null
        ? null
        : forCreate(TechStore.withTimestamps(TechPart.fromJson(part.after.toJson()).toJson()));
    _store.commit(
      (batch) {
        batch.update(_claims.doc(before.id), fields);
        if (partJson != null) {
          final document = _store.collection('workOrders').doc(before.value.woId).collection('parts').doc(part!.id);
          if (part.before == null || part.after.deletedAt == null) {
            // Whole: nothing stays of one that was taken back.
            batch.set(document, partJson);
          } else {
            batch.update(document, {'deletedAt': partJson['deletedAt'], 'updatedAt': FieldValue.serverTimestamp()});
          }
        }
        for (final write in stock) {
          _stock.addToBatch(batch, write);
        }
      },
      refusedAs: stock.isEmpty ? null : FirestoreClaimRepository.stockRefused,
      wasApplied: stock.isEmpty ? null : () => _stock.wasApplied(stock.first),
    );
  }

  /// The same for a change that moves the stock.
  static const stockRefused = 'claim-stock-changed-meanwhile';

  @override
  void setVideo(String partId, String videoId, TechClaimFile? video) => _setFile(partId, 'videos.$videoId', video);

  @override
  void setProof(String partId, TechClaimFile? proof) => _setFile(partId, 'proof', proof);

  void _setFile(String partId, String field, TechClaimFile? file) => _store.commit(
    (batch) => batch.update(_claims.doc(partId), {
      field: file == null ? FieldValue.delete() : TechStore.withTimestamps(file.toJson()),
      'updatedAt': FieldValue.serverTimestamp(),
    }),
  );

  static Map<String, Object?> _changed(TechClaim before, TechClaim after) {
    final json = _checked(after);
    final fields = changes(before.toJson(), json)
      ..remove('videos')
      ..remove('proof');
    return {
      ...TechStore.withTimestamps(fields),
      if (_stepFields.any(fields.containsKey))
        for (final field in _stepFields) field: json[field] ?? FieldValue.delete(),
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }

  static Map<String, Object?> _checked(TechClaim claim) => TechClaim.fromJson(claim.toJson()).toJson();
}
