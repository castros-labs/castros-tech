import 'dart:async';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../providers.dart';
import '../strings.dart';
import 'feedback.dart';
import 'supplier_warranty_fields.dart';

/// Chooses a supplier, or creates one on the way.
class SupplierField extends ConsumerStatefulWidget {
  const SupplierField({
    super.key,
    required this.id,
    required this.name,
    required this.onChanged,
    this.isRequired = true,
  });

  final String? id;

  /// Of [id], in case the supplier is not on this phone yet.
  final String? name;
  final void Function(String? id, TechSupplier? supplier) onChanged;
  final bool isRequired;

  @override
  ConsumerState<SupplierField> createState() => _SupplierFieldState();
}

class _SupplierFieldState extends ConsumerState<SupplierField> {
  static const _new = '+';

  /// The field starts again after a new supplier, or after giving up on one.
  int _version = 0;

  Future<void> _choose(String? choice) async {
    if (choice != _new) return widget.onChanged(choice, ref.read(suppliersProvider).value?.find(choice)?.value);
    // The keyboard of the last field does not come back after it.
    FocusScope.of(context).unfocus();
    final created = await showDialog<({String id, TechSupplier supplier})>(
      context: context,
      builder: (context) => const _NewSupplierDialog(),
    );
    if (!mounted) return;
    setState(() => _version++);
    if (created != null) widget.onChanged(created.id, created.supplier);
  }

  @override
  Widget build(BuildContext context) {
    final suppliers = ref.watch(suppliersProvider).value?.docs ?? const [];
    final id = widget.id;
    return DropdownButtonFormField<String?>(
      key: ValueKey((_version, id)),
      initialValue: id,
      isExpanded: true,
      decoration: InputDecoration(labelText: widget.isRequired ? 'Fornecedor' : 'Fornecedor (opcional)'),
      items: [
        if (!widget.isRequired) const DropdownMenuItem(child: Text('Sem fornecedor')),
        for (final supplier in suppliers)
          if (supplier.value.active || supplier.id == id)
            DropdownMenuItem(
              value: supplier.id,
              child: Text(supplier.value.name, overflow: TextOverflow.ellipsis),
            ),
        // Not on this phone yet.
        if (id != null && !suppliers.any((supplier) => supplier.id == id))
          DropdownMenuItem(
            value: id,
            child: Text(widget.name ?? '', overflow: TextOverflow.ellipsis),
          ),
        const DropdownMenuItem(value: _new, child: Text('Novo fornecedor…')),
      ],
      onChanged: (choice) => unawaited(_choose(choice)),
      validator: (id) => id == null && widget.isRequired ? 'Escolha o fornecedor.' : null,
    );
  }
}

/// Only what a purchase needs. The rest is filled in later, in "Fornecedores".
class _NewSupplierDialog extends ConsumerStatefulWidget {
  const _NewSupplierDialog();

  @override
  ConsumerState<_NewSupplierDialog> createState() => _NewSupplierDialogState();
}

class _NewSupplierDialogState extends ConsumerState<_NewSupplierDialog> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  TechSupplierWarranty? _warranty;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    ({String id, TechSupplier supplier})? created;
    final saved = await attempt(context, () async {
      created = ref.read(supplierActionsProvider).create((
        name: _name.text,
        website: '',
        contact: '',
        warranty: _warranty,
        refundCap: null,
        carrier: '',
        notes: '',
      ), ref.read(suppliersProvider).value?.docs ?? const []);
    });
    if (saved && mounted) Navigator.pop(context, created);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Novo fornecedor'),
    scrollable: true,
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: _name,
            autofocus: true,
            maxLength: 80,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Nome', counterText: ''),
            validator: (text) => (text ?? '').trim().isEmpty ? TechStrings.required : null,
          ),
          const SizedBox(height: 12),
          SupplierWarrantyFields(initial: null, onChanged: (warranty) => _warranty = warranty),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text(CoreStrings.cancel)),
      FilledButton(onPressed: () => unawaited(_save()), child: const Text(TechStrings.save)),
    ],
  );
}
