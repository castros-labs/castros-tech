import 'package:castros_contracts/castros_contracts.dart';

/// Where the money goes to and comes from (RF-TECH-32). Only names: castros-finance maps each key to
/// an account.
typedef Funding = ({List<TechFundingSource> sources, TechMethodFunding methods});

abstract final class FundingRules {
  static const Funding defaults = (
    sources: [
      TechFundingSource(key: 'cash', label: 'Numerário'),
      TechFundingSource(key: 'checking', label: 'Conta à ordem'),
    ],
    methods: TechMethodFunding(cash: 'cash', mbway: 'checking', transfer: 'checking'),
  );

  static String keyOf(TechMethodFunding methods, TechPaymentMethod method) => switch (method) {
    TechPaymentMethod.cash => methods.cash,
    TechPaymentMethod.mbway => methods.mbway,
    TechPaymentMethod.transfer => methods.transfer,
  };

  /// "Cartão A" → `cartao-a`. The key travels in the events and never changes, even when the name does.
  static String newKey(String label, Iterable<String> taken) {
    final slug = normalizeText(label).replaceAll(RegExp('[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
    final base = slug.length < 2 ? 'origem' : slug.substring(0, slug.length.clamp(0, 28));
    var key = base;
    for (var n = 2; taken.contains(key); n++) {
      key = '$base-$n';
    }
    return key;
  }

  /// Keys that payments already carry: those sources cannot be removed.
  static Set<String> used(Iterable<TechWorkOrder> orders) => {
    for (final order in orders)
      for (final payment in (order.payments ?? const <String, TechPayment>{}).values) payment.fundingKey,
  };
}
