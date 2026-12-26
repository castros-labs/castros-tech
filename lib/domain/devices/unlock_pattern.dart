/// Pattern on a 3 × 3 grid, dots numbered from 1 by rows (docs/04-domain/device-passcode.md).
abstract final class UnlockPattern {
  /// The least Android accepts.
  static const minDots = 4;

  /// [path] with [dot] at the end. As on the phone, a dot is used once, and a line that goes over a
  /// free one takes it too: 1 → 3 is 1 → 2 → 3.
  static List<int> add(List<int> path, int dot) {
    if (path.contains(dot)) return path;
    final between = path.isEmpty ? null : _between(path.last, dot);
    return [...path, if (between != null && !path.contains(between)) between, dot];
  }

  static int? _between(int a, int b) {
    final (rowA, columnA) = position(a);
    final (rowB, columnB) = position(b);
    final (rows, columns) = (rowA + rowB, columnA + columnB);
    // The middle of the two is a dot only when both sums are even.
    if (rows.isOdd || columns.isOdd) return null;
    return rows ~/ 2 * 3 + columns ~/ 2 + 1;
  }

  static (int row, int column) position(int dot) => ((dot - 1) ~/ 3, (dot - 1) % 3);

  static String encode(List<int> path) => path.join('-');

  /// Empty when it is not a pattern.
  static List<int> decode(String value) {
    final dots = [for (final part in value.split('-')) int.tryParse(part) ?? 0];
    final isValid = dots.length >= minDots && dots.toSet().length == dots.length && dots.every((d) => d >= 1 && d <= 9);
    return isValid ? dots : const [];
  }
}
