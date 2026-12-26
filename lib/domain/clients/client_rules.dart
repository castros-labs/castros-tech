import 'package:castros_contracts/castros_contracts.dart';

/// Search, duplicates and recommendations (docs/04-domain/clients-devices-gdpr.md).
abstract final class ClientRules {
  static const maxHistory = 50;

  static final _spaces = RegExp(r'\s+');
  static final _notPhone = RegExp(r'[^\d\s+().-]');
  static final _notDigit = RegExp(r'\D');

  static String cleanName(String name) => name.trim().replaceAll(_spaces, ' ');

  /// "joao" finds "João", and "912 345" finds +351912345678 (RF-TECH-02).
  static bool matches(TechClient client, String query) {
    final wanted = normalizeText(query);
    if (wanted.isEmpty) return true;
    if (wanted.split(' ').every(client.nameNormalized.contains)) return true;
    final phone = client.phoneE164;
    if (phone == null || _notPhone.hasMatch(wanted)) return false;
    final digits = wanted.replaceAll(_notDigit, '').replaceFirst(RegExp('^00'), '');
    return digits.isNotEmpty && phone.contains(digits);
  }

  /// Same name or same phone.
  static bool isDuplicate(TechClient client, {required String name, required String? phoneE164}) =>
      client.nameNormalized == normalizeText(name) || (phoneE164 != null && client.phoneE164 == phoneE164);

  /// Counted from the answers, so two devices can never leave it wrong. Direct recommendations
  /// only, without chains.
  static bool wasRecommendedBy(TechClient client, String id) => client.referral.answer.referredByClientId == id;

  /// The [referral] after the client remembered (RF-TECH-88). The same one when nothing changed.
  static TechReferral change(TechReferral referral, TechReferralAnswer answer, {required DateTime at}) {
    if (isSame(referral.answer, answer)) return referral;
    final history = [...?referral.history, TechReferralChange(at: at, from: referral.answer, to: answer)];
    return TechReferral(
      answer: answer,
      recordedAt: at,
      history: history.length > maxHistory ? history.sublist(history.length - maxHistory) : history,
    );
  }

  static bool isSame(TechReferralAnswer a, TechReferralAnswer b) =>
      a.source == b.source &&
      a.referredByClientId == b.referredByClientId &&
      a.referredByName == b.referredByName &&
      a.note == b.note;
}
