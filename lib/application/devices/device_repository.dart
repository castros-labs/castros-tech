import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/doc.dart';

abstract interface class DeviceRepository {
  /// All of them, by brand and model.
  Stream<DocList<TechDevice>> watchDevices();

  String newId();
  void create(String id, TechDevice device);

  /// Writes only what changed.
  void update(Doc<TechDevice> before, TechDevice after);

  /// Asks the server. Offline it throws `RefusedException(needsConnection)`.
  Future<bool> hasWorkOrders(String id);
  void delete(String id);
}
