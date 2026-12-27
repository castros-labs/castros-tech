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

  Future<void> _pick(BuildContext context) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _midnight(value),
      firstDate: first == null ? DateTime(2000) : _midnight(first!),
      lastDate: _midnight(last ?? today()),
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

/// Like [DateField], but it can be empty and in the future: a day something should happen.
class OptionalDateField extends StatelessWidget {
  const OptionalDateField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.first,
    this.last,
  });

  final String label;
  final LisbonDate? value;
  final ValueChanged<LisbonDate?> onChanged;
  final LisbonDate? first;

  /// Two years from now when it is not given.
  final LisbonDate? last;

  Future<void> _pick(BuildContext context) async {
    final from = first ?? today();
    final start = value != null && !value!.isBefore(from) ? value! : from;
    final picked = await showDatePicker(
      context: context,
      initialDate: _midnight(start.isBefore(today()) && value == null ? today() : start),
      firstDate: _midnight(from),
      lastDate: _midnight(last ?? today().addDays(730)),
    );
    if (picked != null) onChanged(LisbonDate(picked.year, picked.month, picked.day));
  }

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: const Icon(Icons.event_outlined),
    title: Text('$label (opcional)'),
    subtitle: Text(value == null ? 'Sem data' : PtFormat.date(value!)),
    trailing: value == null
        ? null
        : IconButton(icon: const Icon(Icons.close), tooltip: 'Tirar a data', onPressed: () => onChanged(null)),
    onTap: () => _pick(context),
  );
}

DateTime _midnight(LisbonDate day) => DateTime(day.year, day.month, day.day);
