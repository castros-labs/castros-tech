import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:material_ui/material_ui.dart';

import '../providers.dart';

/// Row that opens the calendar. Future dates cannot be chosen, nor any outside [first] and [last].
class DateField extends StatelessWidget {
  const DateField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.first,
    this.last,
  });

  final String label;
  final LisbonDate value;
  final ValueChanged<LisbonDate> onChanged;
  final LisbonDate? first;
  final LisbonDate? last;

  static DateTime _date(LisbonDate day) => DateTime(day.year, day.month, day.day);

  Future<void> _pick(BuildContext context) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date(value),
      firstDate: first == null ? DateTime(2000) : _date(first!),
      lastDate: _date(last ?? today()),
    );
    if (picked != null) onChanged(LisbonDate(picked.year, picked.month, picked.day));
  }

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: const Icon(Icons.event_outlined),
    title: Text(label),
    subtitle: Text(PtFormat.date(value)),
    onTap: () => _pick(context),
  );
}
