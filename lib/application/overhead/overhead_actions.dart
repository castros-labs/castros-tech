import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/doc.dart';

import '../../domain/bridge/bridge_rules.dart';
import '../../domain/refusal.dart';
import 'overhead_repository.dart';

/// A purchase as the owner typed it. Empty text is "not given". [fundingKey] null: already paid,
/// castros-finance is not told.
typedef OverheadDraft = ({
  TechOverheadKind kind,
  String description,
  int quantity,
  Money total,
  LisbonDate spentOn,
  String store,
  String? fundingKey,
  String notes,
  LisbonDate? warrantyUntil,
});

/// An expense and its bridge events, as this phone knows them.
typedef OverheadNow = ({Doc<TechOverheadExpense> expense, DocList<BridgeEvent>? events});

/// Use cases of the consumables and tools (RF-TECH-67, 31, 33). A refused change throws
/// [RefusedException].
final class OverheadActions {
  const OverheadActions(this._repository, this._now, this._today);

  final OverheadRepository _repository;
  final DateTime Function() _now;
  final LisbonDate Function() _today;

  /// Returns its id.
  String record(OverheadDraft draft) {
    final id = _repository.newId();
    final expense = _numbered(id, null, _filled(null, draft), null);
    _repository.create(id, expense, BridgeRules.overhead(id, before: null, after: expense));
    return id;
  }

  Future<void> correct(OverheadNow now, OverheadDraft draft) => _change(now, _filled(now.expense.value, draft));

  Future<void> delete(OverheadNow now) => _change(now, now.expense.value.copyWith(deletedAt: _now()));

  /// Takes back [delete]. castros-finance gets the purchase as a new one.
  Future<void> restore(OverheadNow now) => _change(now, now.expense.value.copyWith(deletedAt: null));

  /// [reason] null: the owner has it after all. What it cost stays.
  Future<void> setGone(OverheadNow now, TechToolGoneReason? reason) => _change(
    now,
    now.expense.value.copyWith(
      gone: reason == null ? null : TechToolGone(on: _today(), reason: reason),
    ),
  );

  Future<void> _change(OverheadNow now, TechOverheadExpense changed) async {
    final (:expense, :events) = now;
    final before = expense.value;
    if (changed == before) return;
    final current = events?.find(before.bridgeEventId)?.value;
    final isMoney = BridgeRules.movesOverhead(before, changed) || before.kind != changed.kind;
    // Not on this phone: only the server knows whether Finance already dealt with it.
    if (isMoney && BridgeRules.isOverheadTold(before) && current == null) {
      throw const RefusedException(Refusal.needsConnection);
    }
    final after = _numbered(expense.id, before, changed, current);
    final writes = BridgeRules.overhead(expense.id, before: before, after: after, current: current);
    if (writes.any((write) => write.kind == BridgeWriteKind.reversal)) {
      await _repository.reverse(expense, after, writes);
    } else {
      _repository.update(expense, after, writes);
    }
  }

  /// Gives the event that the money goes on in.
  static TechOverheadExpense _numbered(
    String id,
    TechOverheadExpense? before,
    TechOverheadExpense after,
    BridgeEvent? current,
  ) {
    if (!BridgeRules.isOverheadTold(after) || !BridgeRules.movesOverhead(before, after)) return after;
    // Not seen by Finance yet: it only gets the new values.
    final goesOn = before != null && BridgeRules.isOverheadTold(before) && current?.status == BridgeEventStatus.pending;
    return goesOn ? after : after.copyWith(bridgeEventId: BridgeRules.overheadEventId(id, last: before?.bridgeEventId));
  }

  static TechOverheadExpense _filled(TechOverheadExpense? before, OverheadDraft draft) {
    final isTool = draft.kind == TechOverheadKind.tool;
    return TechOverheadExpense(
      kind: draft.kind,
      description: draft.description.trim(),
      quantity: draft.quantity,
      totalCents: draft.total,
      spentOn: draft.spentOn,
      store: _text(draft.store),
      fundingKey: draft.fundingKey,
      bridgeEventId: before?.bridgeEventId,
      notes: _text(draft.notes),
      warrantyUntil: isTool ? draft.warrantyUntil : null,
      gone: isTool ? before?.gone : null,
      deletedAt: before?.deletedAt,
      schemaVersion: 1,
    );
  }

  static String? _text(String text) => text.trim().isEmpty ? null : text.trim();
}
