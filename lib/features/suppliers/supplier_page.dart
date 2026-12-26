import 'dart:async';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/strings.dart';
import '../../app/widgets/contact_buttons.dart';
import '../../app/widgets/feedback.dart';
import '../../app/widgets/form_fields_view.dart';
import '../../app/widgets/missing_page.dart';
import '../../app/widgets/supplier_warranty_fields.dart';
import '../../domain/suppliers/supplier_rules.dart';

/// New supplier, or one that exists (RF-TECH-81).
class SupplierPage extends ConsumerWidget {
  const SupplierPage({super.key, this.id});

  final String? id;

  @override
  Widget build(BuildContext context, WidgetRef ref) => AsyncDocs(
    value: ref.watch(suppliersProvider),
    builder: (context, suppliers) {
      final supplier = suppliers.find(id);
      if (id != null && supplier == null) return const MissingPage('Este fornecedor já não existe.');
      return _SupplierForm(supplier);
    },
  );
}

class _SupplierForm extends ConsumerStatefulWidget {
  const _SupplierForm(this.initial);

  final Doc<TechSupplier>? initial;

  @override
  ConsumerState<_SupplierForm> createState() => _SupplierFormState();
}

class _SupplierFormState extends ConsumerState<_SupplierForm> {
  final _form = GlobalKey<FormState>();

  /// What the form started from: only what was changed here is written.
  late final _before = widget.initial;
  late final _name = TextEditingController(text: _before?.value.name);
  late final _website = TextEditingController(text: _before?.value.website);
  late final _contact = TextEditingController(text: _before?.value.contact);
  late final _carrier = TextEditingController(text: _before?.value.defaultCarrier);
  late final _notes = TextEditingController(text: _before?.value.notes);
  late TechSupplierWarranty? _warranty = _before?.value.warranty;
  late Money? _refundCap = _before?.value.returnShippingRefundCapCents;

  @override
  void dispose() {
    for (final controller in [_name, _website, _contact, _carrier, _notes]) {
      controller.dispose();
    }
    super.dispose();
  }

  Iterable<Doc<TechSupplier>> get _known => ref.read(suppliersProvider).value?.docs ?? const [];

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final draft = (
      name: _name.text,
      website: _website.text,
      contact: _contact.text,
      warranty: _warranty,
      refundCap: _refundCap,
      carrier: _carrier.text,
      notes: _notes.text,
    );
    final actions = ref.read(supplierActionsProvider);
    final saved = await attempt(context, () async {
      if (_before case final before?) {
        actions.update(before, draft, _known);
      } else {
        actions.create(draft, _known);
      }
    });
    if (saved && mounted) context.pop();
  }

  void _setActive({required bool isActive}) {
    ref.read(supplierActionsProvider).setActive(widget.initial!, isActive: isActive);
    showMessage(context, isActive ? 'Fornecedor reposto' : 'Fornecedor arquivado');
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final isActive = widget.initial?.value.active ?? true;
    final link = SupplierRules.link(widget.initial?.value.website);
    return FormScaffold(
      title: _before == null ? 'Novo fornecedor' : 'Fornecedor',
      actions: [
        if (link != null)
          IconButton(
            icon: const Icon(Icons.open_in_new),
            tooltip: 'Abrir o site',
            onPressed: () => unawaited(openOutside(context, link)),
          ),
        if (_before != null)
          PopupMenuButton<void>(
            itemBuilder: (context) => [
              PopupMenuItem(
                onTap: () => _setActive(isActive: !isActive),
                child: Text(isActive ? 'Arquivar' : 'Repor'),
              ),
            ],
          ),
      ],
      action: TechStrings.save,
      onAction: () => unawaited(_save()),
      child: Form(
        key: _form,
        child: FormFieldsView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _name,
              autofocus: _before == null,
              maxLength: 80,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Nome', counterText: ''),
              validator: (text) => (text ?? '').trim().isEmpty ? TechStrings.required : null,
            ),
            const SizedBox(height: 12),
            SupplierWarrantyFields(initial: _warranty, onChanged: (warranty) => _warranty = warranty),
            const SizedBox(height: 12),
            EuroField(
              label: 'Reembolsa portes até (opcional)',
              helperText: 'Portes de devolução numa reclamação',
              initialValue: _refundCap,
              isRequired: false,
              onChanged: (cap) => _refundCap = cap,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _website,
              maxLength: 300,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(labelText: 'Site (opcional)', counterText: ''),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _contact,
              maxLength: 200,
              decoration: const InputDecoration(labelText: 'Contacto (opcional)', counterText: ''),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _carrier,
              maxLength: 80,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Transportadora das devoluções (opcional)', counterText: ''),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _notes,
              maxLength: 1000,
              minLines: 2,
              maxLines: 6,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Notas (opcional)', counterText: ''),
            ),
          ],
        ),
      ),
    );
  }
}
