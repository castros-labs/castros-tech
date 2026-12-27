import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/store.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../../application/overhead/overhead_repository.dart';
import '../../domain/bridge/bridge_rules.dart';
import '../../domain/refusal.dart';
import 'bridge_producer.dart';
import 'tech_store.dart';

/// `tech/main/overheadExpenses`.
class FirestoreOverheadRepository implements OverheadRepository {
  const FirestoreOverheadRepository(this._store);

  /// Code of a change that the rules refused because castros-finance dealt with the event meanwhile.
  static const refused = 'expense-already-handled';

  /// They go whole. With only what changed, two phones that corrected the same purchase would leave the
  /// amount of one with the day of the other, and not what the event says.
  static const _purchaseFields = ['kind', 'totalCents', 'spentOn', 'fundingKey', 'bridgeEventId'];

  final TechStore _store;

  BridgeProducer get _bridge => BridgeProducer(_store);
  CollectionReference<Map<String, dynamic>> get _expenses => _store.collection('overheadExpenses');

  @override
  Stream<DocList<TechOverheadExpense>> watchExpenses() =>
      _store.watchCached(_expenses, TechOverheadExpense.fromJson, (a, b) {
        final byDay = b.value.spentOn.compareTo(a.value.spentOn);
        return byDay != 0 ? byDay : a.id.compareTo(b.id);
      });

  @override
  Stream<DocList<BridgeEvent>> watchEvents(String id) => _bridge.watchExpense(id);

  @override
  String newId() => _expenses.doc().id;

  @override
  void create(String id, TechOverheadExpense expense, List<BridgeWrite> events) => _commit(
    id,
    expense,
    events,
    (batch) => batch.set(_expenses.doc(id), forCreate(TechStore.withTimestamps(_checked(expense)))),
  );

  @override
  void update(Doc<TechOverheadExpense> before, TechOverheadExpense after, List<BridgeWrite> events) => _commit(
    before.id,
    after,
    events,
    (batch) => batch.update(_expenses.doc(before.id), _changed(before.value, after)),
  );

  void _commit(String id, TechOverheadExpense after, List<BridgeWrite> events, void Function(WriteBatch batch) write) =>
      _store.commit(
        (batch) {
          write(batch);
          for (final event in events) {
            _bridge.addToBatch(batch, event);
          }
        },
        refusedAs: events.isEmpty ? null : refused,
        // Sent again after a lost answer, when Finance had already confirmed the event.
        wasApplied: () => _isStored(id, after),
      );

  Future<bool> _isStored(String id, TechOverheadExpense expense) async {
    try {
      final found = await _store.fromServer(_expenses.where(FieldPath.documentId, isEqualTo: id));
      return found.docs.isNotEmpty && _store.read(found.docs.single, TechOverheadExpense.fromJson)?.value == expense;
    } on Exception {
      return false;
    }
  }

  @override
  Future<void> reverse(Doc<TechOverheadExpense> before, TechOverheadExpense after, List<BridgeWrite> events) async {
    await _store.changeOnServer((transaction) async {
      final document = _expenses.doc(before.id);
      final current = _store.read(await transaction.get(document), TechOverheadExpense.fromJson)?.value;
      // The answer to the last attempt was lost.
      if (current == after) return;
      if (current == null || current != before.value) throw const RefusedException(Refusal.expenseChanged);
      transaction.update(document, _changed(before.value, after));
      _bridge.reverse(transaction, events);
    });
  }

  static Map<String, Object?> _changed(TechOverheadExpense before, TechOverheadExpense after) {
    final json = _checked(after);
    final fields = changes(before.toJson(), json);
    return {
      ...TechStore.withTimestamps(fields),
      if (_purchaseFields.any(fields.containsKey))
        for (final field in _purchaseFields) field: json[field] ?? FieldValue.delete(),
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }

  static Map<String, Object?> _checked(TechOverheadExpense expense) =>
      TechOverheadExpense.fromJson(expense.toJson()).toJson();
}
