import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../providers.dart';

/// Where money came from or went to (RF-TECH-32), or nothing to tell castros-finance.
class FundingField extends ConsumerWidget {
  const FundingField({
    super.key,
    required this.label,
    required this.value,
    required this.untold,
    required this.untoldHelp,
    required this.onChanged,
    this.isRequired = true,
  });

  /// Not a source: castros-finance is not told.
  static const untoldKey = '';

  /// What a choice is stored as.
  static String? stored(String? choice) => choice == untoldKey ? null : choice;

  final String label;

  /// Null: not chosen yet.
  final String? value;
  final String untold;
  final String untoldHelp;
  final ValueChanged<String?> onChanged;
  final bool isRequired;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sources = ref.watch(fundingProvider).sources;
    final value = this.value;
    return DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        helperMaxLines: 3,
        helperText: value == untoldKey ? untoldHelp : 'A Finance recebe um aviso para confirmar',
      ),
      items: [
        for (final source in sources)
          DropdownMenuItem(
            value: source.key,
            child: Text(source.label, overflow: TextOverflow.ellipsis),
          ),
        if (value != null && value != untoldKey && !sources.any((source) => source.key == value))
          DropdownMenuItem(value: value, child: Text(value)),
        DropdownMenuItem(
          value: untoldKey,
          child: Text(untold, overflow: TextOverflow.ellipsis),
        ),
      ],
      onChanged: onChanged,
      validator: (key) => key == null && isRequired ? 'Escolha a origem do dinheiro.' : null,
    );
  }
}
