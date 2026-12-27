import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/parts/part_actions.dart';
import '../domain/claims/claim_rules.dart';
import '../domain/refusal.dart';
import 'providers.dart';

/// Parts of the work order with a claim to their supplier.
Set<String> claimedParts(WidgetRef ref, String orderId) =>
    ClaimRules.claimedOf(ref.read(claimsProvider).value?.docs ?? const [], orderId);

/// The question may have been open for a while: every change is made on what is stored now.
PartsNow partsNow(WidgetRef ref, String orderId) {
  final order = ref.read(workOrdersProvider).value?.find(orderId);
  if (order == null) throw const RefusedException(Refusal.workOrderChanged);
  return (
    order: order,
    parts: ref.read(partsProvider(orderId)).value?.docs ?? const [],
    events: ref.read(bridgeEventsProvider(orderId)).value,
    items: ref.read(stockProvider).value,
    claimed: claimedParts(ref, orderId),
  );
}
