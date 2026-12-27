import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/doc.dart';

import '../../domain/bridge/bridge_rules.dart';
import '../../domain/parts/part_rules.dart';
import '../../domain/stock/stock_rules.dart';

abstract interface class ClaimRepository {
  /// All of them, the deleted ones too, by the id of their part.
  Stream<DocList<TechClaim>> watchClaims();

  String newFileId();

  /// [isAgain] when a deleted claim of the same part is on this phone: nothing of it stays.
  void create(String partId, TechClaim claim, {required bool isAgain});

  /// Writes only what changed, and never the files.
  void update(Doc<TechClaim> before, TechClaim after, List<BridgeWrite> events);

  /// The same, once castros-finance dealt with some of the money. On the server, so that two phones
  /// never both reverse it. Offline it throws `RefusedException(needsConnection)`.
  Future<void> reverse(Doc<TechClaim> before, TechClaim after, List<BridgeWrite> events);

  /// The replacement arrived, or did not after all: the claim and the [part] or the [stock] together.
  void replace(Doc<TechClaim> before, TechClaim after, {PartEdit? part, List<StockWrite> stock});

  /// Null takes it out.
  void setVideo(String partId, String videoId, TechClaimFile? video);
  void setProof(String partId, TechClaimFile? proof);
}
