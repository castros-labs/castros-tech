import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/doc.dart';

import '../files/photo_rules.dart';
import '../parts/part_rules.dart';

enum ClaimCover { inWarranty, exceptionWindow, expired, noWarranty, notReceived }

/// How a claim opened today begins. [daysExpired] is only there once the warranty is over.
typedef ClaimStart = ({ClaimCover cover, LisbonDate? until, int? daysExpired});

/// Money of a claim. A refund is negative.
typedef ClaimCost = ({LisbonDate on, Money amount});

/// How a supplier answered the claims it had.
typedef ClaimStats = ({int open, int accepted, int decided});

/// Claims to the suppliers (RF-TECH-79, 80, 83, 84, 86; docs/04-domain/suppliers-and-warranty-claims.md,
/// `tech-warranty.json`). A claim has the id of its part.
abstract final class ClaimRules {
  /// Of all the claims of a work order.
  static const maxVideos = 5;
  static const maxVideoMegabytes = 200;
  static const maxVideoBytes = maxVideoMegabytes * 1024 * 1024;

  /// Suppliers still accept some claims in these days.
  static const _exceptionDays = 30;

  /// Bought from someone or taken from the stock, and still of this work order.
  static bool canClaim(TechPart part) =>
      part.deletedAt == null &&
      (PartRules.isBought(part) || PartRules.isFromStock(part) || part.supplierId != null) &&
      !(part.keepOnArrival ?? false) &&
      (part.state == TechPartState.ordered || PartRules.isHere(part));

  /// [boughtOn] is only for a part from the stock: nobody knows which lot it came from, and the day it
  /// entered the repair says nothing.
  static ClaimStart start(
    TechPart part, {
    required TechSupplierWarranty? warranty,
    required LisbonDate? boughtOn,
    required LisbonDate today,
  }) {
    final until = PartRules.warrantyUntil(PartRules.isFromStock(part) ? boughtOn : part.receivedOn, warranty);
    if (until == null) {
      final isOnItsWay = part.state == TechPartState.ordered;
      return (cover: isOnItsWay ? ClaimCover.notReceived : ClaimCover.noWarranty, until: null, daysExpired: null);
    }
    final expired = until.daysUntil(today);
    return (
      cover: expired <= 0
          ? ClaimCover.inWarranty
          : expired <= _exceptionDays
          ? ClaimCover.exceptionWindow
          : ClaimCover.expired,
      until: until,
      daysExpired: expired > 0 ? expired : null,
    );
  }

  static bool needsException(ClaimStart start) => start.cover != ClaimCover.inWarranty;

  static bool isConfirmed(TechClaim claim) =>
      claim.status == TechClaimStatus.confirmedReplacement || claim.status == TechClaimStatus.confirmedRefund;

  static bool awaitsReplacement(TechClaim claim) =>
      claim.status == TechClaimStatus.confirmedReplacement && claim.replacement == null;

  /// "O fornecedor reembolsa os portes?": only when the fault was confirmed and there was something to pay.
  static bool isShippingRefundAsked(TechClaim claim) =>
      isConfirmed(claim) && (claim.shipment?.shippingCents.isPositive ?? false);

  static Money proposedShippingRefund(TechClaim claim, Money? cap) {
    final paid = claim.shipment?.shippingCents ?? Money.zero;
    return cap != null && cap < paid ? cap : paid;
  }

  /// Still waits for the owner, for the supplier, or for something that was promised.
  static bool isOpen(TechClaim claim) =>
      claim.deletedAt == null &&
      (switch (claim.status) {
            TechClaimStatus.exceptionRequested || TechClaimStatus.rmaOpen || TechClaimStatus.shipped => true,
            _ => false,
          } ||
          awaitsReplacement(claim) ||
          claim.partRefund?.state == TechRefundState.expected ||
          claim.shippingRefund?.state == TechRefundState.expected ||
          isShippingRefundAsked(claim) && claim.shippingRefund == null);

  static LisbonDate lastStepOn(TechClaim claim) => [
    claim.openedOn,
    ?claim.exceptionDecidedOn,
    ?claim.rmaOpenedOn,
    ?claim.shipment?.shippedOn,
    ?claim.resolvedOn,
    ?claim.replacement?.receivedOn,
    ?claim.partRefund?.receivedOn,
    ?claim.shippingRefund?.receivedOn,
  ].reduce((a, b) => a.isBefore(b) ? b : a);

  /// The replacement costs 0: the faulty part was already counted.
  static List<ClaimCost> costs(TechClaim claim) => [
    if (claim.shipment case TechClaimShipment(:final shippedOn, :final shippingCents) when shippingCents.isPositive)
      (on: shippedOn, amount: shippingCents),
    for (final refund in [claim.partRefund, claim.shippingRefund])
      if (refund case TechClaimRefund(state: TechRefundState.received, :final receivedOn?, :final amountCents)
          when amountCents.isPositive)
        (on: receivedOn, amount: -amountCents),
  ];

  static Money cost(TechClaim claim) => Money.sum(costs(claim).map((cost) => cost.amount));

  static ClaimStats stats(Iterable<TechClaim> claims) {
    final kept = [...claims.where((claim) => claim.deletedAt == null)];
    final accepted = kept.where(isConfirmed).length;
    return (
      open: kept.where(isOpen).length,
      accepted: accepted,
      decided:
          accepted +
          kept
              .where(
                (claim) => claim.status == TechClaimStatus.rejected || claim.status == TechClaimStatus.exceptionRefused,
              )
              .length,
    );
  }

  /// How many more videos the claims of a work order can have.
  static int videoRoom(int count) => (maxVideos - count).clamp(0, maxVideos);

  static int videosOf(Iterable<Doc<TechClaim>> claims, String woId) => claims
      .where((claim) => claim.value.woId == woId && claim.value.deletedAt == null)
      .fold(0, (sum, claim) => sum + claim.value.videos.length);

  static FilePlace videoPlace(String woNumber, String videoId, DateTime addedAt) =>
      _place(woNumber, 'avaria', videoId, addedAt, 'mp4');
  static FilePlace proofPlace(String woNumber, String proofId, DateTime addedAt) =>
      _place(woNumber, 'envio', proofId, addedAt, 'jpg');

  static FilePlace _place(String woNumber, String what, String id, DateTime addedAt, String extension) {
    final photo = PhotoRules.place(woNumber, id, addedAt);
    final rest = photo.name.substring(woNumber.length, photo.name.length - '.jpg'.length);
    return (folder: photo.folder, name: '${woNumber}_$what$rest.$extension');
  }

  // ------------------------------------------------------------------ steps

  static TechClaim decideException(TechClaim claim, {required bool isAccepted, required LisbonDate on}) =>
      claim.copyWith(
        status: isAccepted ? TechClaimStatus.rmaOpen : TechClaimStatus.exceptionRefused,
        exceptionDecidedOn: on,
      );

  /// Sent, or the shipment as it should have been.
  static TechClaim ship(TechClaim claim, TechClaimShipment shipment) => claim.copyWith(
    status: claim.status == TechClaimStatus.rmaOpen ? TechClaimStatus.shipped : claim.status,
    shipment: shipment,
    // Nothing was paid after all: nothing to give back.
    shippingRefund: shipment.shippingCents.isPositive ? claim.shippingRefund : null,
  );

  /// [refund] is what the supplier promised for the part. Money and parts only count once they arrive.
  static TechClaim resolve(TechClaim claim, TechClaimStatus result, {required LisbonDate on, Money? refund}) =>
      claim.copyWith(
        status: result,
        resolvedOn: on,
        partRefund: result == TechClaimStatus.confirmedRefund
            ? TechClaimRefund(state: TechRefundState.expected, amountCents: refund!)
            : null,
      );

  /// One step back, null when there is none. What was received has to be taken back first.
  static TechClaimStatus? previous(TechClaim claim) => claim.replacement != null
      ? null
      : claim.resolvedOn != null
      ? claim.shipment == null
            ? TechClaimStatus.rmaOpen
            : TechClaimStatus.shipped
      : claim.status == TechClaimStatus.shipped
      ? TechClaimStatus.rmaOpen
      : claim.isException && claim.exceptionDecidedOn != null
      ? TechClaimStatus.exceptionRequested
      : null;

  static TechClaim back(TechClaim claim) => switch (previous(claim)) {
    null => claim,
    final status when claim.resolvedOn != null => claim.copyWith(
      status: status,
      resolvedOn: null,
      partRefund: null,
      shippingRefund: null,
    ),
    TechClaimStatus.rmaOpen => claim.copyWith(status: TechClaimStatus.rmaOpen, shipment: null),
    final status => claim.copyWith(
      status: status,
      exceptionDecidedOn: null,
      rmaNumber: null,
      rmaOpenedOn: null,
      instructions: null,
    ),
  };

  /// Only without money or a replacement.
  static bool canDelete(TechClaim claim) => costs(claim).isEmpty && claim.replacement == null;

  /// The files arrive by themselves, whenever there is a connection.
  static bool isSame(TechClaim a, TechClaim b) => _withoutFiles(a) == _withoutFiles(b);
  static TechClaim _withoutFiles(TechClaim claim) => claim.copyWith(videos: const {}, proof: null);

  /// Id of the new part that a supplier sent instead of [partId]. The same on two phones.
  static String replacementId(String partId) => '${partId}r';

  /// Whether the part [id] came from one of the claims of the parts [claimed].
  static bool isReplacement(String id, Set<String> claimed) => claimed.any((part) => replacementId(part) == id);

  /// Parts of a work order that have a claim.
  static Set<String> claimedOf(Iterable<Doc<TechClaim>> claims, String woId) => {
    for (final claim in claims)
      if (claim.value.woId == woId && claim.value.deletedAt == null) claim.id,
  };

  /// Used in the repair, at no cost. Its own warranty starts now.
  static TechPart replacementOf(
    TechPart part,
    TechClaim claim, {
    required LisbonDate on,
    required TechSupplierWarranty? warranty,
    required bool isDelivered,
  }) => TechPart(
    source: TechPartSource.purchase,
    state: TechPartState.received,
    priceBookId: part.priceBookId,
    partType: part.partType,
    description: part.description,
    model: part.model,
    quantity: part.quantity,
    supplierId: claim.supplierId,
    supplierName: claim.supplierName,
    receivedOn: on,
    warranty: warranty,
    warrantyUntil: PartRules.warrantyUntil(on, warranty),
    unitCostCents: Money.zero,
    margin: const TechMargin(mode: TechMarginMode.price, value: 0),
    clientUnitCents: Money.zero,
    isGift: false,
    isExtra: true,
    isWarrantyWork: isDelivered ? true : null,
    schemaVersion: 1,
  );
}
