import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/doc.dart';

import '../../domain/clients/client_rules.dart';
import '../../domain/refusal.dart';
import 'client_repository.dart';

/// Fields of the form. Empty text is "not given".
typedef ClientDraft = ({String name, String? phoneE164, String email, String notes});

/// Use cases of the clients (RF-TECH-01, 02, 87…89). A refused change throws [RefusedException].
final class ClientActions {
  const ClientActions(this._repository, this._now);

  final ClientRepository _repository;
  final DateTime Function() _now;

  /// Id of the new client.
  String create(ClientDraft draft, TechReferralAnswer answer) {
    final id = _repository.newId();
    _repository.create(id, build(draft, answer, at: _now()));
    return id;
  }

  static TechClient build(ClientDraft draft, TechReferralAnswer answer, {required DateTime at}) {
    final name = ClientRules.cleanName(draft.name);
    return TechClient(
      name: name,
      nameNormalized: normalizeText(name),
      phoneE164: draft.phoneE164,
      email: _email(draft.email),
      notes: _text(draft.notes),
      referral: TechReferral(answer: answer, recordedAt: at),
      schemaVersion: 1,
    );
  }

  void update(Doc<TechClient> before, ClientDraft draft) {
    final name = ClientRules.cleanName(draft.name);
    _repository.update(
      before,
      before.value.copyWith(
        name: name,
        nameNormalized: normalizeText(name),
        phoneE164: draft.phoneE164,
        email: _email(draft.email),
        notes: _text(draft.notes),
      ),
    );
  }

  void changeReferral(Doc<TechClient> client, TechReferralAnswer answer) {
    if (answer.referredByClientId == client.id) throw const RefusedException(Refusal.recommendsItself);
    final referral = ClientRules.change(client.value.referral, answer, at: _now());
    _repository.update(client, client.value.copyWith(referral: referral));
  }

  void addReward(Doc<TechClient> client, LisbonDate on, String note) =>
      _setRewards(client, [...?client.value.referralRewards, TechReferralReward(on: on, note: note.trim())]);

  void removeReward(Doc<TechClient> client, TechReferralReward reward) {
    final rewards = [...?client.value.referralRewards];
    // One only: two can be the same.
    final index = rewards.indexWhere((other) => other.on == reward.on && other.note == reward.note);
    if (index < 0) return;
    _setRewards(client, rewards..removeAt(index));
  }

  void _setRewards(Doc<TechClient> client, List<TechReferralReward> rewards) =>
      _repository.update(client, client.value.copyWith(referralRewards: rewards.isEmpty ? null : rewards));

  /// Only one that never had a work order nor recommended anybody.
  Future<void> delete(String id) async {
    if (await _repository.hasWorkOrders(id)) throw const RefusedException(Refusal.clientHasWorkOrders);
    if (await _repository.recommendedOthers(id)) throw const RefusedException(Refusal.clientRecommendedOthers);
    await _repository.delete(id);
  }

  static String? _text(String text) => text.trim().isEmpty ? null : text.trim();
  static String? _email(String text) => _text(text)?.toLowerCase();
}
