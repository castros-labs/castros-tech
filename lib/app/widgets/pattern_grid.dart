import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../domain/devices/unlock_pattern.dart';

/// The 3 × 3 grid with a pattern on it: numbered dots, the first one highlighted. With [onChanged]
/// it can be drawn, with a finger or dot by dot.
class PatternGrid extends StatefulWidget {
  const PatternGrid({super.key, required this.path, this.onChanged});

  final List<int> path;
  final ValueChanged<List<int>>? onChanged;

  @override
  State<PatternGrid> createState() => _PatternGridState();
}

class _PatternGridState extends State<PatternGrid> {
  static const _size = 240.0;
  static const _cell = _size / 3;

  /// Of the line being drawn: the next build may come after several moves.
  List<int> _path = const [];

  static Offset _center(int dot) {
    final (row, column) = UnlockPattern.position(dot);
    return Offset((column + 0.5) * _cell, (row + 0.5) * _cell);
  }

  static int? _dotAt(Offset point) {
    for (var dot = 1; dot <= 9; dot++) {
      if ((_center(dot) - point).distance <= _cell * 0.36) return dot;
    }
    return null;
  }

  void _add(int? dot) {
    if (dot == null) return;
    final path = UnlockPattern.add(_path, dot);
    if (path.length == _path.length) return;
    _path = path;
    widget.onChanged!(path);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final canDraw = widget.onChanged != null;
    final grid = SizedBox.square(
      dimension: _size,
      child: CustomPaint(
        painter: _PatternPainter(
          widget.path,
          line: scheme.primary,
          free: scheme.outline,
          onLine: scheme.onPrimary,
          text: scheme.onSurface,
        ),
        child: canDraw
            ? Stack(
                children: [
                  for (var dot = 1; dot <= 9; dot++)
                    Positioned.fromRect(
                      rect: Rect.fromCenter(center: _center(dot), width: _cell, height: _cell),
                      child: Semantics(
                        button: true,
                        selected: widget.path.contains(dot),
                        label: 'Ponto $dot',
                        onTap: () {
                          _path = widget.path;
                          _add(dot);
                        },
                      ),
                    ),
                ],
              )
            : null,
      ),
    );
    if (!canDraw) {
      return Semantics(label: 'Padrão: ${widget.path.join(', ')}', image: true, child: grid);
    }
    return GestureDetector(
      // A finger on the grid draws; it does not scroll the page.
      onPanDown: (details) {
        final dot = _dotAt(details.localPosition);
        // Touching a dot that is already used starts again.
        _path = dot != null && widget.path.contains(dot) ? const [] : widget.path;
        _add(dot);
      },
      onPanUpdate: (details) => _add(_dotAt(details.localPosition)),
      child: grid,
    );
  }
}

class _PatternPainter extends CustomPainter {
  const _PatternPainter(this.path, {required this.line, required this.free, required this.onLine, required this.text});

  final List<int> path;
  final Color line;
  final Color free;
  final Color onLine;
  final Color text;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = line
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 6;
    for (var i = 1; i < path.length; i++) {
      final (from, to) = (_PatternGridState._center(path[i - 1]), _PatternGridState._center(path[i]));
      canvas.drawLine(from, to, stroke);
      _arrow(canvas, from, to);
    }
    for (var dot = 1; dot <= 9; dot++) {
      final center = _PatternGridState._center(dot);
      final isUsed = path.contains(dot);
      final radius = _PatternGridState._cell * 0.24;
      if (isUsed) canvas.drawCircle(center, radius, Paint()..color = line);
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..color = isUsed ? line : free
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      if (path.isNotEmpty && path.first == dot) {
        canvas.drawCircle(center, radius + 6, stroke..strokeWidth = 3);
        stroke.strokeWidth = 6;
      }
      final label = TextPainter(
        text: TextSpan(
          text: '$dot',
          style: TextStyle(color: isUsed ? onLine : text, fontSize: 16, fontWeight: FontWeight.w600),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      label.paint(canvas, center - Offset(label.width / 2, label.height / 2));
    }
  }

  /// In the middle of each line: which way it goes.
  void _arrow(Canvas canvas, Offset from, Offset to) {
    final middle = Offset.lerp(from, to, 0.55)!;
    final angle = (to - from).direction;
    final head = Path()..moveTo(middle.dx, middle.dy);
    for (final side in const [0.6, -0.6]) {
      final tail = Offset.fromDirection(angle + math.pi - side, 13);
      head
        ..moveTo(middle.dx, middle.dy)
        ..lineTo(middle.dx + tail.dx, middle.dy + tail.dy);
    }
    canvas.drawPath(
      head,
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 5,
    );
  }

  @override
  bool shouldRepaint(_PatternPainter old) => old.path != path || old.line != line || old.text != text;
}
