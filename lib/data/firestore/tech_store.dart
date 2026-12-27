import 'dart:async';

import 'package:castros_core/store.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../../domain/refusal.dart';

/// `tech/main` and its collections.
class TechStore extends DomainStore {
  TechStore({required super.marks}) : super('tech');

  /// The copy on the phone changes at once; the commit itself only ends when the server answers, so
  /// nothing waits for it. When the rules refuse it, [refusedAs] tells the owner why instead of the code.
  ///
  /// Sent twice after a lost answer, a batch leaves the same. One that moves the stock has increments:
  /// the rules refuse its copy, as they do with an entry of the audit, and [wasApplied] finds out that
  /// the first one got in.
  void commit(void Function(WriteBatch batch) fill, {String? refusedAs, Future<bool> Function()? wasApplied}) {
    final batch = db.batch();
    fill(batch);
    unawaited(
      batch.commit().catchError((Object error) async {
        final code = error is FirebaseException ? error.code : error.runtimeType.toString();
        if (code == 'permission-denied' && wasApplied != null && await wasApplied()) {
          debugPrint('tech: repeated write refused');
          return;
        }
        debugPrint('tech: write refused ($code)');
        addWriteError(code == 'permission-denied' ? refusedAs ?? code : code);
      }),
    );
  }

  /// For a deletion that was sent twice.
  Future<bool> isGone(DocumentReference<Map<String, dynamic>> document) async =>
      (await fromServer(document.parent.where(FieldPath.documentId, isEqualTo: document.id))).docs.isEmpty;

  /// Writes only what changed between two versions of a document.
  void commitChanges(
    DocumentReference<Map<String, dynamic>> document,
    Map<String, Object?> before,
    Map<String, Object?> after,
  ) {
    final fields = changes(before, after);
    if (fields.isEmpty) return;
    commit((batch) => batch.update(document, {...withTimestamps(fields), 'updatedAt': FieldValue.serverTimestamp()}));
  }

  @override
  Future<QuerySnapshot<Map<String, dynamic>>> fromServer(Query<Map<String, dynamic>> query) async {
    try {
      return await super.fromServer(query);
    } on NeedsConnection {
      throw const RefusedException(Refusal.needsConnection);
    }
  }

  /// A change that the owner waits for: all that can go wrong has something to tell them.
  Future<T> changeOnServer<T>(Future<T> Function(Transaction transaction) change) async {
    try {
      return await onServer(change);
    } on FirebaseException catch (error) {
      debugPrint('tech: change refused (${error.code})');
      throw const RefusedException(Refusal.serverRefused);
    }
  }

  @override
  Future<T> onServer<T>(Future<T> Function(Transaction transaction) change) async {
    try {
      return await super.onServer(change);
    } on NeedsConnection {
      throw const RefusedException(Refusal.needsConnection);
    }
  }

  /// The contracts carry instants (`*At`) as text; Firestore keeps them as timestamps.
  static Map<String, Object?> withTimestamps(Map<String, Object?> json) => {
    for (final MapEntry(:key, :value) in json.entries)
      key: switch (value) {
        final String text when key == 'at' || key.endsWith('At') => Timestamp.fromDate(DateTime.parse(text)),
        _ => _nested(value),
      },
  };

  static Object? _nested(Object? value) => switch (value) {
    final Map<String, Object?> map => withTimestamps(map),
    final List<Object?> list => [for (final item in list) _nested(item)],
    _ => value,
  };
}
