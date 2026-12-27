import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/doc.dart';

import '../../domain/bridge/bridge_rules.dart';
import '../../domain/parts/part_rules.dart';
import '../../domain/stock/stock_rules.dart';
import '../price_book/price_book_repository.dart';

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

typedef DeletedFile = ({String id, bool isPhoto, DriveFileRef? file});

abstract interface class WorkOrderRepository {
  /// All of them, the newest first.
  Stream<DocList<TechWorkOrder>> watchWorkOrders();

  /// Parts of a work order, also the ones left out (`deletedAt`), by description.
  Stream<DocList<TechPart>> watchParts(String orderId);

  ({String clientId, String deviceId, String orderId}) newIds();
  String newPartId();
  void create(IntakeWrites writes);

  /// Writes only what changed, together with the [parts], what they take from the [stock] or give
  /// back to it, what the price [book] learns and the [events] for castros-finance. The history only changes through [history]. A new quote is always written whole, with the price and
  /// the costs that came from it: two devices never leave half of each.
  void update(
    Doc<TechWorkOrder> before,
    TechWorkOrder after, {
    HistoryEdit? history,
    List<PartEdit> parts,
    List<StockWrite> stock,
    List<PriceBookWrite> book,
    List<BridgeWrite> events,
  });

  /// Events for castros-finance of a work order (`bridge/main/events`).
  Stream<DocList<BridgeEvent>> watchEvents(String orderId);

  /// Writes the payment [id] of [after] and its [events] together. The other payments are not
  /// touched: another device may have added some.
  void savePayment(Doc<TechWorkOrder> before, String id, TechWorkOrder after, List<BridgeWrite> events);

  /// A correction of what castros-finance already dealt with: only on the server, and only while the
  /// payment there is still [before]. Offline it throws `RefusedException(needsConnection)`.
  Future<void> reversePayment(
    String orderId,
    String id, {
    required TechPayment before,
    required TechPayment after,
    required List<BridgeWrite> events,
  });

  /// The same for the purchase of the only part in [outcome]: only while the part there is still as
  /// it was before.
  Future<void> reversePurchase(Doc<TechWorkOrder> order, WorkOrderOutcome outcome, List<BridgeWrite> events);

  /// The same for the shipment [number]: only while it is still [before] there.
  Future<void> reverseShipment(
    Doc<TechWorkOrder> order,
    String number,
    WorkOrderOutcome outcome,
    List<BridgeWrite> events, {
    required TechReturnShipment before,
  });

  /// Gives the final number. Nothing happens when it already has one or was deleted. Offline it
  /// throws `RefusedException(needsConnection)`, like the other three below.
  Future<void> assignNumber(String id);

  /// Number of the next work order. Null while none has a final number and the first one was not
  /// chosen.
  Future<int?> nextNumber();
  Future<void> setFirstNumber(int number);

  /// Only one that is still in the first state and has no money received nor parts bought or taken
  /// from the stock. Its photos and PDFs, for the ones that are in the owner's Drive.
  Future<List<DeletedFile>> delete(String id);
}
