import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/store.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../../application/price_book/price_book_repository.dart';
import 'tech_store.dart';

/// `tech/main/priceBook`.
class FirestorePriceBookRepository implements PriceBookRepository {
  const FirestorePriceBookRepository(this._store);

  final TechStore _store;

  @override
  Stream<DocList<TechPriceBookEntry>> watchEntries() => _store.watchCached(
    _store.collection('priceBook'),
    TechPriceBookEntry.fromJson,
    (a, b) => normalizeText(_name(a.value)).compareTo(normalizeText(_name(b.value))),
  );

  static String _name(TechPriceBookEntry entry) => '${entry.model} ${entry.description}';

  @override
  void write(PriceBookWrite entry) => _store.commit((batch) => addToBatch(_store, batch, entry));

  /// Whether the part is new or another phone wrote it first, nothing of the other one is lost.
  /// Written twice it leaves the same.
  static void addToBatch(TechStore store, WriteBatch batch, PriceBookWrite entry) {
    final document = store.collection('priceBook').doc(entry.id);
    // Not `mergeFields`: with it, `arrayUnion` starts again from an empty list.
    batch.set(document, {
      ...entry.fields,
      // Merged key by key, so what the new margin does not have is taken out.
      if (entry.fields['lastMargin'] case final Map<String, Object?> margin)
        'lastMargin': {
          for (final key in const ['mode', 'value', 'profileId']) key: margin[key] ?? FieldValue.delete(),
        },
      // Only the shops given here change. An empty map would take out the others.
      if (entry.prices.isNotEmpty)
        'competitors': {
          for (final MapEntry(key: shop, value: price) in entry.prices.entries)
            shop: price?.toJson() ?? FieldValue.delete(),
        },
      if (entry.quotedIn case final order?) 'quotedIn': FieldValue.arrayUnion([order]),
      if (entry.isNew) 'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    for (final (:id, :value) in entry.observations) {
      batch.set(
        document.collection('observations').doc(id),
        forCreate(TechPriceObservation.fromJson(value.toJson()).toJson()),
      );
    }
  }
}
