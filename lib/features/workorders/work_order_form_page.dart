import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/strings.dart';
import '../../app/widgets/date_field.dart';
import '../../app/widgets/missing_page.dart';
import '../../app/widgets/warranty_fields.dart';
import '../../domain/workorders/work_order_rules.dart';
import 'status_dialogs.dart';

/// The texts, the warranty and, once delivered, the price. The state changes on the page of the work
/// order; the client and the device never change.
class WorkOrderFormPage extends ConsumerWidget {
  const WorkOrderFormPage(this.id, {super.key});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) => AsyncDocs(
    value: ref.watch(workOrdersProvider),
    builder: (context, orders) {
      final order = orders.find(id);
      return order == null ? const MissingPage('Esta reparação já não existe.') : _WorkOrderForm(order);
    },
  );
}

class _WorkOrderForm extends ConsumerStatefulWidget {
  const _WorkOrderForm(this.order);

  final Doc<TechWorkOrder> order;

  @override
  ConsumerState<_WorkOrderForm> createState() => _WorkOrderFormState();
}

class _WorkOrderFormState extends ConsumerState<_WorkOrderForm> {
  final _form = GlobalKey<FormState>();

  /// What the form started from: only what was changed here is written.
  late final Doc<TechWorkOrder> _before = widget.order;
  late final TechWorkOrder _order = _before.value;
  late final _problem = TextEditingController(text: _order.reportedProblem);
  late final _damage = TextEditingController(text: _order.visibleDamage);
  late final _diagnosis = TextEditingController(text: _order.diagnosis);
  late final _resolution = TextEditingController(text: _order.resolution);
  late final _days = TextEditingController(text: '${_order.repairWarranty.days}');
  late bool _hasWarranty = _order.repairWarranty.enabled;
  late LisbonDate _receivedOn = _order.receivedOn;
  late Money? _price = _order.finalPriceCents;

  bool get _wasDelivered => _order.deliveredOn != null;

  @override
  void dispose() {
    _problem.dispose();
    _damage.dispose();
    _diagnosis.dispose();
    _resolution.dispose();
    _days.dispose();
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    ref.read(workOrderActionsProvider).edit(_before, (
      problem: _problem.text,
      damage: _damage.text,
      diagnosis: _diagnosis.text,
      resolution: _resolution.text,
      receivedOn: _receivedOn,
      hasWarranty: _hasWarranty,
      warrantyDays: _hasWarranty ? int.parse(_days.text) : _order.repairWarranty.days,
      finalPrice: _wasDelivered ? _price : null,
    ));
    context.pop();
  }

  Widget _text(TextEditingController controller, String label, {int maxLength = 2000, bool isRequired = false}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          controller: controller,
          maxLength: maxLength,
          minLines: 2,
          maxLines: 6,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(labelText: label, counterText: ''),
          validator: (text) => isRequired && (text ?? '').trim().isEmpty ? TechStrings.required : null,
        ),
      );

  @override
  Widget build(BuildContext context) => FormScaffold(
    title: 'Editar ${WorkOrderRules.number(widget.order.value)}',
    action: TechStrings.save,
    onAction: _save,
    child: Form(
      key: _form,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _text(_problem, 'Problema', maxLength: 1000, isRequired: true),
            _text(_damage, 'Danos visíveis (opcional)', maxLength: 1000),
            _text(_diagnosis, 'Diagnóstico (opcional)'),
            _text(
              _resolution,
              'Resolução: o que foi feito',
              isRequired: _wasDelivered || widget.order.value.status == WoStatus.ready,
            ),
            const Text(TechStrings.noPersonalData),
            const SizedBox(height: 12),
            if (_wasDelivered) FinalPriceField(initialValue: _price, onChanged: (price) => _price = price),
            DateField(
              label: 'Data de receção',
              value: _receivedOn,
              last: _order.deliveredOn,
              onChanged: (on) => setState(() => _receivedOn = on),
            ),
            WarrantyFields(isOn: _hasWarranty, onChanged: (isOn) => setState(() => _hasWarranty = isOn), days: _days),
          ],
        ),
      ),
    ),
  );
}
