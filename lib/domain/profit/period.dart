import 'package:castros_contracts/castros_contracts.dart';

/// A month, or a whole year when [month] is null.
final class Period {
  const Period.year(this.year) : month = null;
  Period.month(YearMonth of) : year = of.year, month = of.month;

  final int year;
  final int? month;

  bool contains(LisbonDate day) => day.year == year && (month == null || day.month == month);

  /// The next one, or an earlier one when [by] is negative.
  Period move(int by) => switch (month) {
    final month? => Period.month(YearMonth(year, month).addMonths(by)),
    null => Period.year(year + by),
  };

  /// All of it is after [day].
  bool isAfter(LisbonDate day) => year > day.year || year == day.year && (month ?? 1) > day.month;

  @override
  bool operator ==(Object other) => other is Period && other.year == year && other.month == month;

  @override
  int get hashCode => Object.hash(year, month);
}
