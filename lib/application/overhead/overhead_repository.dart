import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/doc.dart';

import '../../domain/bridge/bridge_rules.dart';

abstract interface class OverheadRepository {
  /// All of them, the deleted ones too, the newest first.
  Stream<DocList<TechOverheadExpense>> watchExpenses();

  /// What castros-finance did with one of them.
  Stream<DocList<BridgeEvent>> watchEvents(String id);

  String newId();

  void create(String id, TechOverheadExpense expense, List<BridgeWrite> events);

  /// Writes only what changed.
  void update(Doc<TechOverheadExpense> before, TechOverheadExpense after, List<BridgeWrite> events);

  /// The same, once castros-finance dealt with the purchase. On the server, so that two phones never
  /// both reverse it. Offline it throws `RefusedException(needsConnection)`.
  Future<void> reverse(Doc<TechOverheadExpense> before, TechOverheadExpense after, List<BridgeWrite> events);
}
