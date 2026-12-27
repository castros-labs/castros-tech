import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/doc.dart';

import '../../domain/bridge/bridge_rules.dart';
import '../../domain/claims/claim_rules.dart';
import '../../domain/parts/part_rules.dart';
import '../../domain/refusal.dart';
import '../../domain/stock/stock_rules.dart';
import '../../domain/workorders/work_order_rules.dart';
import 'claim_repository.dart';

/// What the owner says when a claim opens. [boughtOn] is only for a part from the stock.
typedef ClaimDraft = ({
  String supplierId,
  String supplierName,
  TechSupplierWarranty? warranty,
  LisbonDate? boughtOn,
  String description,
});

typedef RmaDraft = ({String number, LisbonDate? openedOn, String instructions});

/// A claim with its work order and the bridge events, as this phone knows them.
typedef ClaimNow = ({Doc<TechClaim> claim, Doc<TechWorkOrder> order, DocList<BridgeEvent>? events});

/// Use cases of the claims to the suppliers (RF-TECH-79, 80, 83, 84). The claim and the events for
/// castros-finance are written together. A refused change throws [RefusedException].
final class ClaimActions {
  const ClaimActions(this._repository, this._now, this._today);

  final ClaimRepository _repository;
  final DateTime Function() _now;
  final LisbonDate Function() _today;

  String newFileId() => _repository.newFileId();

  /// [before] is the claim that the part had, if any. The files of the [videoIds] are sent afterwards.
  void open(
    Doc<TechPart> part, {
    required String orderId,
    required ClaimDraft draft,
    required List<String> videoIds,
    required Doc<TechClaim>? before,
  }) {
    if (before != null && before.value.deletedAt == null) throw const RefusedException(Refusal.partHasClaim);
    if (!ClaimRules.canClaim(part.value)) throw const RefusedException(Refusal.workOrderChanged);
    final start = ClaimRules.start(part.value, warranty: draft.warranty, boughtOn: draft.boughtOn, today: _today());
    final isException = ClaimRules.needsException(start);
    final at = _now();
    final old = before?.value;
    _repository.create(
      part.id,
      TechClaim(
        woId: orderId,
        partName: [part.value.description, part.value.model].where((text) => text.isNotEmpty).join(' · '),
        supplierId: draft.supplierId,
        supplierName: draft.supplierName,
        boughtOn: draft.boughtOn,
        warrantyUntil: start.until,
        openedOn: _today(),
        description: draft.description.trim(),
        status: isException ? TechClaimStatus.exceptionRequested : TechClaimStatus.rmaOpen,
        isException: isException,
        videos: {for (final id in videoIds) id: TechClaimFile(addedAt: at)},
        shippingEventId: old?.shippingEventId ?? BridgeRules.claimEventId(part.id, ClaimMoney.ret),
        partRefundEventId: old?.partRefundEventId ?? BridgeRules.claimEventId(part.id, ClaimMoney.rfd),
        shippingRefundEventId: old?.shippingRefundEventId ?? BridgeRules.claimEventId(part.id, ClaimMoney.retrfd),
        stockMovementId: old?.stockMovementId,
        schemaVersion: 1,
      ),
      isAgain: before != null,
    );
  }

  Future<void> describe(ClaimNow now, String description) =>
      _change(now, now.claim.value.copyWith(description: description.trim()));

  Future<void> decideException(ClaimNow now, {required bool isAccepted, required LisbonDate on}) =>
      _change(now, ClaimRules.decideException(now.claim.value, isAccepted: isAccepted, on: on));

  Future<void> setRma(ClaimNow now, RmaDraft draft) => _change(
    now,
    now.claim.value.copyWith(
      rmaNumber: _text(draft.number),
      rmaOpenedOn: draft.openedOn,
      instructions: _text(draft.instructions),
    ),
  );

  Future<void> ship(ClaimNow now, TechClaimShipment shipment) =>
      _change(now, ClaimRules.ship(now.claim.value, shipment));

  Future<void> resolve(ClaimNow now, TechClaimStatus result, {required LisbonDate on, Money? refund}) =>
      _change(now, ClaimRules.resolve(now.claim.value, result, on: on, refund: refund));

  /// Null: the question about the shipping was not answered yet.
  Future<void> setRefund(ClaimNow now, ClaimMoney which, TechClaimRefund? refund) => _change(
    now,
    which == ClaimMoney.rfd
        ? now.claim.value.copyWith(partRefund: refund)
        : now.claim.value.copyWith(shippingRefund: refund),
  );

  Future<void> goBack(ClaimNow now) => _change(now, ClaimRules.back(now.claim.value));

  /// The event ids stay: another claim of the same part goes on from them.
  Future<void> delete(ClaimNow now) {
    if (!ClaimRules.canDelete(now.claim.value)) throw const RefusedException(Refusal.claimChanged);
    return _change(now, now.claim.value.copyWith(deletedAt: _now()));
  }

  Future<void> _change(ClaimNow now, TechClaim changed) async {
    final (:claim, :order, :events) = now;
    final before = claim.value;
    if (changed == before) return;
    BridgeEvent? find(String id) => events?.find(id)?.value;
    // Not on this phone: only the server knows whether Finance already dealt with it.
    final isUnknown = ClaimMoney.values.any((money) {
      final old = BridgeRules.claimMoney(before, money);
      return old != null && old != BridgeRules.claimMoney(changed, money) && find(money.eventId(before)) == null;
    });
    if (isUnknown) throw const RefusedException(Refusal.needsConnection);
    final after = BridgeRules.withClaimEventIds(claim.id, before, changed, find);
    final writes = BridgeRules.claim(
      partId: claim.id,
      woNumber: WorkOrderRules.number(order.value),
      before: before,
      after: after,
      current: find,
    );
    if (writes.any((write) => write.kind == BridgeWriteKind.reversal)) {
      await _repository.reverse(claim, after, writes);
    } else {
      _repository.update(claim, after, writes);
    }
  }

  /// Used in the repair, at no cost. Its state and its price stay.
  void useReplacement(
    ClaimNow now,
    Doc<TechPart> part, {
    required LisbonDate on,
    required TechSupplierWarranty? warranty,
    required TechPart? stored,
  }) {
    _checkWaiting(now);
    final id = ClaimRules.replacementId(part.id);
    _repository.replace(
      now.claim,
      now.claim.value.copyWith(
        replacement: TechClaimReplacement(receivedOn: on, partId: id),
      ),
      part: (
        id: id,
        before: stored,
        after: ClaimRules.replacementOf(
          part.value,
          now.claim.value,
          on: on,
          warranty: warranty,
          isDelivered: now.order.value.deliveredOn != null,
        ),
      ),
    );
  }

  void stockReplacement(
    ClaimNow now,
    Doc<TechPart> part, {
    required LisbonDate on,
    required DocList<TechStockItem>? items,
  }) {
    _checkWaiting(now);
    final stock = Stock(items?.docs, at: _now(), on: on, woId: now.order.id);
    final (:itemId, :movementId) = stock.addReplacement(
      part.id,
      part.value,
      now.order.value.deviceSnapshot.category,
      last: now.claim.value.stockMovementId,
    );
    _repository.replace(
      now.claim,
      now.claim.value.copyWith(
        replacement: TechClaimReplacement(receivedOn: on, stockItemId: itemId, movementId: movementId),
        stockMovementId: movementId,
      ),
      stock: stock.writes,
    );
  }

  /// It did not arrive after all. [stored] is the new part, when it is in the repair, and [claimed] the
  /// parts with a claim of their own.
  void takeBackReplacement(
    ClaimNow now,
    Doc<TechPart>? part, {
    required TechPart? stored,
    required Set<String> claimed,
    required DocList<TechStockItem>? items,
  }) {
    final claim = now.claim.value;
    final replacement = claim.replacement;
    if (replacement == null) throw const RefusedException(Refusal.claimChanged);
    final after = claim.copyWith(replacement: null);
    if (replacement.partId case final id?) {
      if (claimed.contains(id)) throw const RefusedException(Refusal.partHasClaim);
      if (stored == null) throw const RefusedException(Refusal.needsConnection);
      // Of a cancelled work order, it already went to the stock.
      if (!PartRules.isHere(stored)) throw const RefusedException(Refusal.claimChanged);
      _repository.replace(now.claim, after, part: (id: id, before: stored, after: stored.copyWith(deletedAt: _now())));
      return;
    }
    if (part == null) throw const RefusedException(Refusal.needsConnection);
    final stock = Stock(items?.docs, at: _now(), on: _today(), woId: now.order.id);
    final movementId = stock.removeReplacement(
      now.claim.id,
      replacement.stockItemId!,
      part.value.quantity,
      last: claim.stockMovementId!,
    );
    _repository.replace(now.claim, after.copyWith(stockMovementId: movementId), stock: stock.writes);
  }

  static void _checkWaiting(ClaimNow now) {
    if (!ClaimRules.awaitsReplacement(now.claim.value)) throw const RefusedException(Refusal.claimChanged);
  }

  static String? _text(String text) => text.trim().isEmpty ? null : text.trim();
}
