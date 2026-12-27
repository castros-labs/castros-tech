import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/doc.dart';

import '../profit/period.dart';

typedef OverheadTotals = ({Money consumables, Money tools});

/// Consumables and tools (RF-TECH-67; docs/04-domain/consumables-and-tools.md, `tech-overhead.json`).
/// They never belong to a work order: they only lower the profit of the month.
abstract final class OverheadRules {
  static Iterable<Doc<TechOverheadExpense>> current(Iterable<Doc<TechOverheadExpense>> expenses) =>
      expenses.where((expense) => expense.value.deletedAt == null);

  static OverheadTotals totals(Iterable<TechOverheadExpense> expenses, Period period) {
    Money of(TechOverheadKind kind) => Money.sum([
      for (final expense in expenses)
        if (expense.deletedAt == null && expense.kind == kind && period.contains(expense.spentOn)) expense.totalCents,
    ]);
    return (consumables: of(TechOverheadKind.consumable), tools: of(TechOverheadKind.tool));
  }

  /// Every word, in what it is, in the shop or in the notes.
  static bool matches(TechOverheadExpense expense, String query) {
    final text = normalizeText([expense.description, ?expense.store, ?expense.notes].join(' '));
    return normalizeText(query).split(' ').every(text.contains);
  }

  /// The register: what the owner has, or had and is [gone] now.
  static bool isInRegister(TechOverheadExpense expense, {required bool gone}) =>
      expense.kind == TechOverheadKind.tool && expense.deletedAt == null && (expense.gone != null) == gone;

  static bool isInWarranty(TechOverheadExpense tool, LisbonDate today) =>
      isInRegister(tool, gone: false) && tool.warrantyUntil != null && !today.isAfter(tool.warrantyUntil!);

  /// Shops already used, the last one first, that have [text].
  static List<String> stores(Iterable<TechOverheadExpense> expenses, String text) {
    final wanted = normalizeText(text);
    final found = <String, String>{};
    for (final expense in [...expenses]..sort((a, b) => b.spentOn.compareTo(a.spentOn))) {
      final store = expense.store;
      if (store == null || expense.deletedAt != null) continue;
      final key = normalizeText(store);
      if (key != wanted && key.contains(wanted)) found.putIfAbsent(key, () => store);
    }
    return [...found.values.take(5)];
  }
}
