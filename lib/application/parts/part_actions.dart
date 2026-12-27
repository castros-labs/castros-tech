import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/doc.dart';

import '../../domain/bridge/bridge_rules.dart';
import '../../domain/claims/claim_rules.dart';
import '../../domain/parts/part_rules.dart';
import '../../domain/price_book/price_book_rules.dart';
import '../../domain/refusal.dart';
import '../../domain/stock/stock_rules.dart';
import '../../domain/workorders/work_order_rules.dart';
import '../price_book/price_book_repository.dart';
import '../quotes/quote_actions.dart';
import '../workorders/work_order_repository.dart';

/// The work order as it is now, with its parts, their bridge events and the stock as this phone knows
/// them.
typedef PartsNow = ({
  Doc<TechWorkOrder> order,
  List<Doc<TechPart>> parts,
  DocList<BridgeEvent>? events,
  DocList<TechStockItem>? items,

  /// Parts with a claim to their supplier: their purchase stays as it is.
  Set<String> claimed,
});

/// Use cases of the parts from the purchase to the installation (RF-TECH-16, 18, 31, 33, 82). The
/// part, the work order and the event for castros-finance are written together. A refused change
/// throws [RefusedException].
final class PartActions {
  const PartActions(this._repository, this._now, this._today);

  final WorkOrderRepository _repository;
  final DateTime Function() _now;
  final LisbonDate Function() _today;

  /// [book] is the price book, null while it is not known.
  WorkOrderOutcome buy(PartsNow now, PurchaseDraft draft, DocList<TechPriceBookEntry>? book) {
    QuoteActions.checkKnown(now.order.value, now.parts);
    final outcome = _numbered(PartRules.buy(now.order.value, now.parts, draft, at: _now()));
    _repository.update(
      now.order,
      outcome.order,
      history: _history(now.order, outcome.order),
      parts: outcome.parts,
      book: _learn(now.order, outcome.parts, draft.orderedOn, book),
      events: [for (final edit in outcome.parts) ..._events(now, edit)],
    );
    return outcome;
  }

  /// [before] is the part as the owner saw it. When Finance already dealt with the purchase and the
  /// money changes, this needs the server: two phones must not both correct it.
  Future<void> correct(
    PartsNow now,
    String id,
    PurchaseDraft draft,
    DocList<TechPriceBookEntry>? book, {
    required TechPart before,
  }) {
    _checkSame(now, id, before);
    return _change(
      now,
      PartRules.correct(now.order.value, now.parts, id, draft, at: _now()),
      on: draft.orderedOn,
      book: book,
    );
  }

  Future<void> cancel(PartsNow now, String id, {required TechPart before}) {
    _checkUnclaimed(now, id);
    _checkSame(now, id, before);
    return _change(now, PartRules.cancel(now.order.value, now.parts, id, at: _now()));
  }

  WorkOrderOutcome arrive(PartsNow now, String id, LisbonDate on) =>
      _write(now, PartRules.arrive(now.order.value, now.parts, id, on: on, at: _now(), stock: _stock(now)));

  WorkOrderOutcome putBack(PartsNow now, String id) {
    _checkUnclaimed(now, id);
    return _write(now, PartRules.putBack(now.order.value, now.parts, id, at: _now()));
  }

  WorkOrderOutcome setInstalled(PartsNow now, String id, {required bool isInstalled}) => _write(
    now,
    PartRules.setInstalled(now.order.value, now.parts, id, on: isInstalled ? _today() : null, at: _now()),
  );

  WorkOrderOutcome addExtra(PartsNow now, ExtraDraft draft) => _write(
    now,
    PartRules.addExtra(now.order.value, now.parts, _repository.newPartId(), draft, at: _now(), stock: _stock(now)),
  );

  WorkOrderOutcome useStock(PartsNow now, String id, String itemId) =>
      _write(now, PartRules.useStock(now.order.value, now.parts, id, itemId, at: _now(), stock: _stock(now)));

  WorkOrderOutcome returnToStock(PartsNow now, String id) =>
      _write(now, PartRules.returnToStock(now.order.value, now.parts, id, at: _now(), stock: _stock(now)));

  WorkOrderOutcome remove(PartsNow now, String id) {
    // It leaves in the claim that it came from.
    if (ClaimRules.isReplacement(id, now.claimed)) throw const RefusedException(Refusal.partHasClaim);
    _checkUnclaimed(now, id);
    return _write(now, PartRules.remove(now.order.value, now.parts, id, at: _now()));
  }

  Stock _stock(PartsNow now) =>
      Stock(now.items?.docs, at: _now(), on: _today(), woId: now.order.id, claimed: now.claimed);

  WorkOrderOutcome _write(PartsNow now, WorkOrderOutcome outcome) {
    QuoteActions.checkKnown(now.order.value, now.parts);
    _repository.update(
      now.order,
      outcome.order,
      history: _history(now.order, outcome.order),
      parts: outcome.parts,
      stock: outcome.stock,
    );
    return outcome;
  }

  /// [on] is null when the purchase is gone.
  Future<void> _change(
    PartsNow now,
    WorkOrderOutcome changed, {
    LisbonDate? on,
    DocList<TechPriceBookEntry>? book,
  }) async {
    QuoteActions.checkKnown(now.order.value, now.parts);
    final edit = changed.parts.single;
    final before = edit.before!;
    // Not on this phone: only the server knows whether Finance already dealt with it.
    if (BridgeRules.movesPurchase(before, edit.after) && BridgeRules.isTold(before) && _event(now, before) == null) {
      throw const RefusedException(Refusal.needsConnection);
    }
    final outcome = _numbered(changed, now: now);
    final events = _events(now, outcome.parts.single);
    final learned = on == null || before.unitCostCents == outcome.parts.single.after.unitCostCents
        ? const <PriceBookWrite>[]
        : _learn(now.order, outcome.parts, on, book);
    if (events.any((write) => write.kind == BridgeWriteKind.reversal)) {
      await _repository.reversePurchase(now.order, outcome, events);
      _repository.update(now.order, now.order.value, book: learned);
    } else {
      _repository.update(now.order, outcome.order, parts: outcome.parts, book: learned, events: events);
    }
  }

  static void _checkUnclaimed(PartsNow now, String id) {
    if (now.claimed.contains(id)) throw const RefusedException(Refusal.partHasClaim);
  }

  static void _checkSame(PartsNow now, String id, TechPart before) {
    if (now.parts.where((part) => part.id == id).firstOrNull?.value != before) {
      throw const RefusedException(Refusal.workOrderChanged);
    }
  }

  /// Gives the event that the purchase of each part goes on in.
  static WorkOrderOutcome _numbered(WorkOrderOutcome outcome, {PartsNow? now}) => (
    order: outcome.order,
    parts: [
      for (final (:id, :before, :after) in outcome.parts)
        (
          id: id,
          before: before,
          after: BridgeRules.isTold(after) && BridgeRules.movesPurchase(before!, after) && !_goesOn(now, before)
              ? after.copyWith(bridgeEventId: BridgeRules.partEventId(id, last: before.bridgeEventId))
              : after,
        ),
    ],
    stock: outcome.stock,
  );

  /// Its event was not seen by Finance yet, so it only gets the new values.
  static bool _goesOn(PartsNow? now, TechPart before) =>
      now != null && BridgeRules.isTold(before) && _event(now, before)?.status == BridgeEventStatus.pending;

  static BridgeEvent? _event(PartsNow now, TechPart part) => now.events?.find(part.bridgeEventId)?.value;

  static List<BridgeWrite> _events(PartsNow now, PartEdit edit) => BridgeRules.purchase(
    woId: now.order.id,
    woNumber: WorkOrderRules.number(now.order.value),
    partId: edit.id,
    before: edit.before!,
    after: edit.after,
    current: _event(now, edit.before!),
  );

  static HistoryEdit? _history(Doc<TechWorkOrder> before, TechWorkOrder after) =>
      after.lastStatusChangeAt == before.value.lastStatusChangeAt
      ? null
      : (add: after.statusHistory.last, remove: null);

  /// The next quote starts from what the part really cost (RF-TECH-68).
  static List<PriceBookWrite> _learn(
    Doc<TechWorkOrder> order,
    List<PartEdit> parts,
    LisbonDate on,
    DocList<TechPriceBookEntry>? book,
  ) => [
    for (final (id: _, before: _, after: part) in parts)
      // The quote already wrote the entry of its parts. One of the owner may need all of it.
      if (part.unitCostCents.isPositive && (book != null || !PartRules.isExtra(part)))
        (
          id: part.priceBookId,
          isNew: _isNew(part, book),
          fields: {
            if (_isNew(part, book)) ...{
              'partKey': PriceBookRules.partKey(
                order.value.deviceSnapshot.category,
                part.model,
                part.partType,
                part.description,
              ),
              'deviceCategory': order.value.deviceSnapshot.category.wire,
              'model': part.model,
              'partType': part.partType.wire,
              'description': part.description,
              'comparable': PriceBookRules.isComparable(part.partType),
              'lastQuotedOn': on.toString(),
              'schemaVersion': 1,
            },
            'lastCostCents': part.unitCostCents.cents,
          },
          prices: const {},
          quotedIn: _isNew(part, book) ? order.id : null,
          observations: [
            (
              id: 'cost-${order.id}-$on',
              value: TechPriceObservation(
                kind: TechObservationKind.cost,
                priceCents: part.unitCostCents,
                observedOn: on,
                woId: order.id,
                schemaVersion: 1,
              ),
            ),
          ],
        ),
  ];

  static bool _isNew(TechPart part, DocList<TechPriceBookEntry>? book) =>
      book != null && book.find(part.priceBookId) == null;
}
