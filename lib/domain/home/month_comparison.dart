import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/doc.dart';
import 'package:castros_core/home.dart';

import '../profit/period.dart';
import '../profit/profit.dart';

/// "Este mês" of "Hoje" (RF-TECH-51; `comparisons` of `tech-profit.json`), with the same [Profit] as
/// its own page.
final class MonthComparison {
  const MonthComparison._(this.current, this.previous, this.previousMonth);

  factory MonthComparison.of(
    Iterable<Doc<TechWorkOrder>> orders,
    Iterable<TechOverheadExpense> expenses,
    Iterable<Doc<TechClaim>> claims,
    LisbonDate today,
  ) {
    final previousMonth = PreviousMonth.of(today);
    final before = Period.month(previousMonth.month);
    return MonthComparison._(
      Profit.of(orders, expenses, claims, Period.month(today.yearMonth)),
      Profit.of(orders, expenses, claims, before).isEmpty
          ? null
          : Profit.of(orders, expenses, claims, before.upTo(previousMonth.until)),
      previousMonth,
    );
  }

  final Profit current;

  /// Null when nothing at all happened in [previousMonth].
  final Profit? previous;
  final PreviousMonth previousMonth;
}
