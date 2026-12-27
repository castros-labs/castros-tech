import 'package:castros_contracts/castros_contracts.dart';

import '../../domain/bridge/bridge_rules.dart';
import '../../domain/parts/closure_rules.dart';
import '../../domain/parts/part_rules.dart';
import '../../domain/refusal.dart';
import '../../domain/stock/stock_rules.dart';
import '../../domain/workorders/work_order_rules.dart';
import '../workorders/work_order_repository.dart';
import 'part_actions.dart';

/// Use cases of what a cancelled work order kept or sent back (RF-TECH-70, 71). The work order, its
/// parts, the stock and the events for castros-finance are written together. A refused change throws
/// [RefusedException].
final class ClosureActions {
  const ClosureActions(this._repository, this._now, this._today);

  final WorkOrderRepository _repository;
  final DateTime Function() _now;
  final LisbonDate Function() _today;

  /// A kept part waits for a decision again.
  void undecide(PartsNow now, String id) {
    final stock = Stock(now.items?.docs, at: _now(), on: _today(), woId: now.order.id, claimed: now.claimed);
    final outcome = ClosureRules.undecide(now.order.value, now.parts, id, stock: stock);
    _repository.update(now.order, outcome.order, parts: outcome.parts, stock: outcome.stock);
  }

  /// The claim of a part was deleted.
  void unclaim(PartsNow now, String id) {
    final outcome = ClosureRules.unclaim(now.order.value, now.parts, id);
    if (outcome.parts.isNotEmpty) _repository.update(now.order, outcome.order, parts: outcome.parts);
  }

  /// [before] is the shipment as the owner saw it. When Finance already dealt with its money and that
  /// changes, this needs the server: two phones must not both correct it.
  Future<void> change(
    PartsNow now,
    String number,
    TechReturnShipment Function(TechReturnShipment shipment) change, {
    required TechReturnShipment before,
  }) {
    final current = _known(now, before);
    final after = BridgeRules.withEventIds(before, change(before), current);
    final order = now.order.value;
    return _write(
      now,
      number,
      (
        order: order.copyWith(returnShipments: {...?order.returnShipments, number: after}),
        parts: const [],
        stock: const [],
      ),
      before: before,
      after: after,
      current: current,
    );
  }

  /// It was never sent: its parts wait for a decision again.
  Future<void> annul(PartsNow now, String number, {required TechReturnShipment before}) => _write(
    now,
    number,
    ClosureRules.annulShipment(now.order.value, now.parts, number),
    before: before,
    after: null,
    current: _known(now, before),
  );

  Future<void> _write(
    PartsNow now,
    String number,
    WorkOrderOutcome outcome, {
    required TechReturnShipment before,
    required TechReturnShipment? after,
    required BridgeEvent? Function(String eventId) current,
  }) async {
    if (now.order.value.returnShipments?[number] != before) throw const RefusedException(Refusal.workOrderChanged);
    if (before == after) return;
    final events = BridgeRules.shipment(
      woId: now.order.id,
      woNumber: WorkOrderRules.number(now.order.value),
      before: before,
      after: after,
      current: current,
    );
    if (events.any((write) => write.kind == BridgeWriteKind.reversal)) {
      return _repository.reverseShipment(now.order, number, outcome, events, before: before);
    }
    _repository.update(now.order, outcome.order, parts: outcome.parts, events: events);
  }

  /// Events of [shipment]. Not on this phone, only the server knows whether Finance already dealt with
  /// them.
  static BridgeEvent? Function(String eventId) _known(PartsNow now, TechReturnShipment shipment) {
    BridgeEvent? find(String id) => now.events?.find(id)?.value;
    if (BridgeRules.toldEvents(shipment).any((id) => find(id) == null)) {
      throw const RefusedException(Refusal.needsConnection);
    }
    return find;
  }
}
