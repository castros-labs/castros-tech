import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/doc.dart';

/// What an intake writes, all together or nothing.
typedef IntakeWrites = ({
  ({String id, TechClient client})? newClient,
  ({String id, TechDevice device})? newDevice,
  ({Doc<TechDevice> before, TechDevice after})? changedDevice,
  ({String id, TechWorkOrder order}) order,
});

/// A new entry of the history, or one to take back. They go one by one, so that a change made
/// meanwhile on another device stays.
typedef HistoryEdit = ({TechStatusChange? add, TechStatusChange? remove});

abstract interface class WorkOrderRepository {
  /// All of them, the newest first.
  Stream<DocList<TechWorkOrder>> watchWorkOrders();

  ({String clientId, String deviceId, String orderId}) newIds();
  void create(IntakeWrites writes);

  /// Writes only what changed. The history only changes through [history].
  void update(Doc<TechWorkOrder> before, TechWorkOrder after, {HistoryEdit? history});

  /// Gives the final number. Nothing happens when it already has one or was deleted. Offline it
  /// throws `RefusedException(needsConnection)`, like the other three below.
  Future<void> assignNumber(String id);

  /// Number of the next work order. Null while none has a final number and the first one was not
  /// chosen.
  Future<int?> nextNumber();
  Future<void> setFirstNumber(int number);

  /// Only one that is still in the first state.
  Future<void> delete(String id);
}
