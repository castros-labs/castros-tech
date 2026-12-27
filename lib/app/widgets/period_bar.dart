import 'package:castros_core/castros_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/profit/period.dart';
import '../strings.dart';

/// The month or the year on screen, with an arrow to each side. The future has nothing to show.
class PeriodBar extends StatelessWidget {
  const PeriodBar({super.key, required this.period, required this.onChanged});

  final Period period;
  final ValueChanged<Period> onChanged;

  @override
  Widget build(BuildContext context) {
    final next = period.move(1);
    final unit = period.month == null ? 'Ano' : 'Mês';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.chevron_left),
            tooltip: '$unit anterior',
            onPressed: period.year <= 2000 ? null : () => onChanged(period.move(-1)),
          ),
          Expanded(
            child: Semantics(
              container: true,
              header: true,
              liveRegion: true,
              child: Text(
                TechStrings.period(period),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.chevron_right),
            tooltip: '$unit seguinte',
            onPressed: next.isAfter(today()) ? null : () => onChanged(next),
          ),
        ],
      ),
    );
  }
}
