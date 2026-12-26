/// Why a change was refused. The screens turn it into text.
enum Refusal {
  recommendsItself,
  clientHasWorkOrders,
  clientRecommendedOthers,
  deviceHasWorkOrders,
  needsConnection,
  statusChange,
  workOrderChanged,
  workOrderInProgress,
  numberingStarted,
  refundTooHigh,
  hasPayments,
  hasPurchases,
  orderedQuantity,
  supplierExists,
}

final class RefusedException implements Exception {
  const RefusedException(this.refusal);

  final Refusal refusal;

  @override
  String toString() => 'RefusedException(${refusal.name})';
}
