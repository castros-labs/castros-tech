/// Why a change was refused. The screens turn it into text.
enum Refusal {
  recommendsItself,
  clientHasWorkOrders,
  clientRecommendedOthers,
  deviceHasWorkOrders,
  needsConnection,
  serverRefused,
  statusChange,
  workOrderChanged,
  stockChanged,
  workOrderInProgress,
  numberingStarted,
  refundTooHigh,
  hasPayments,
  hasPurchases,
  orderedQuantity,
  supplierExists,
  stockUsed,
  hasStockParts,
  expenseChanged,
  fileUnreadable,
  fileTooBig,
  partHasClaim,
  claimChanged,
  videoUnreadable,
  videoTooBig,
}

final class RefusedException implements Exception {
  const RefusedException(this.refusal);

  final Refusal refusal;

  @override
  String toString() => 'RefusedException(${refusal.name})';
}
