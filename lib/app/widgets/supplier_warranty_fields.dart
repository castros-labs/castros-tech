import 'package:castros_contracts/castros_contracts.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Warranty of a supplier or of a part (RF-TECH-18, 81), inside a [Form]. Start again with another
/// key when the warranty is changed from outside.
class SupplierWarrantyFields extends StatefulWidget {
  const SupplierWarrantyFields({super.key, required this.initial, required this.onChanged});

  final TechSupplierWarranty? initial;

  /// Null without a warranty, or while the number is not valid.
  final ValueChanged<TechSupplierWarranty?> onChanged;

  @override
  State<SupplierWarrantyFields> createState() => _SupplierWarrantyFieldsState();
}

class _SupplierWarrantyFieldsState extends State<SupplierWarrantyFields> {
  static const _units = {null: 'Sem garantia', TechWarrantyUnit.months: 'Meses', TechWarrantyUnit.days: 'Dias'};

  late TechWarrantyUnit? _unit = widget.initial?.unit;
  late final _value = TextEditingController(text: widget.initial?.value.toString());

  @override
  void dispose() {
    _value.dispose();
    super.dispose();
  }

  static bool _isValid(int? value) => value != null && value >= 1 && value <= 3650;

  void _changed() {
    final value = int.tryParse(_value.text);
    final unit = _unit;
    widget.onChanged(unit != null && _isValid(value) ? TechSupplierWarranty(unit: unit, value: value!) : null);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      DropdownButtonFormField<TechWarrantyUnit?>(
        initialValue: _unit,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Garantia do fornecedor'),
        items: [
          for (final MapEntry(key: unit, value: label) in _units.entries)
            DropdownMenuItem(value: unit, child: Text(label)),
        ],
        onChanged: (unit) {
          setState(() => _unit = unit);
          _changed();
        },
      ),
      if (_unit != null) ...[
        const SizedBox(height: 12),
        TextFormField(
          controller: _value,
          maxLength: 4,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(
            labelText: _unit == TechWarrantyUnit.months ? 'Quantos meses' : 'Quantos dias',
            counterText: '',
          ),
          validator: (text) => _isValid(int.tryParse(text ?? '')) ? null : 'Indique entre 1 e 3650.',
          onChanged: (_) => _changed(),
        ),
      ],
    ],
  );
}
