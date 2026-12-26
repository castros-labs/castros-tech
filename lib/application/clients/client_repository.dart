import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/doc.dart';

abstract interface class ClientRepository {
  /// All of them, by name.
  Stream<DocList<TechClient>> watchClients();

  String newId();
  void create(String id, TechClient client);

  /// Writes only what changed.
  void update(Doc<TechClient> before, TechClient after);

  /// These two ask the server. Offline they throw `RefusedException(needsConnection)`.
  Future<bool> hasWorkOrders(String id);
  Future<bool> recommendedOthers(String id);

  /// With the devices of the client.
  Future<void> delete(String id);
}
