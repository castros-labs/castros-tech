import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/strings.dart';
import '../../app/widgets/section_title.dart';

/// From when on something waits for too long, and the notifications of this phone (RF-TECH-53, 54, 85).
class AlertsPage extends ConsumerStatefulWidget {
  const AlertsPage({super.key});

  @override
  ConsumerState<AlertsPage> createState() => _AlertsPageState();
}

class _AlertsPageState extends ConsumerState<AlertsPage> {
  final _form = GlobalKey<FormState>();
  late final TechAlerts _before = ref.read(alertDaysProvider);
  late final _ready = TextEditingController(text: '${_before.readyDays}');
  late final _stalled = TextEditingController(text: '${_before.stalledDays}');
  late final _late = TextEditingController(text: '${_before.partLateDays}');

  @override
  void dispose() {
    _ready.dispose();
    _stalled.dispose();
    _late.dispose();
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    ref.read(setAlertDaysProvider)(
      TechAlerts(
        stalledDays: int.parse(_stalled.text),
        readyDays: int.parse(_ready.text),
        partLateDays: int.parse(_late.text),
      ),
    );
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final scheduler = ref.watch(alertSchedulerProvider);
    return FormScaffold(
      title: 'Avisos',
      action: TechStrings.save,
      onAction: _save,
      child: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            const SectionTitle('Avisar ao fim de'),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Column(
                children: [
                  _DaysField(_ready, label: 'Dias pronta sem ser levantada'),
                  const SizedBox(height: 12),
                  _DaysField(_stalled, label: 'Dias parada no mesmo estado'),
                  const SizedBox(height: 12),
                  _DaysField(
                    _late,
                    label: 'Dias desde a encomenda',
                    helper: 'Só para peças sem data prevista. As outras estão atrasadas no dia seguinte a essa data.',
                  ),
                ],
              ),
            ),
            const SectionTitle('Notificações neste telemóvel'),
            ReminderNotice(permission: scheduler, title: 'Notificações desligadas', message: 'Toque para as permitir.'),
            ListTile(
              title: const Text('Escolher os avisos que recebe'),
              subtitle: const Text(
                'Às 09:00, e outra vez de 7 em 7 dias até resolver. Mostram só o número da reparação.',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: scheduler.openSettings,
            ),
          ],
        ),
      ),
    );
  }
}

class _DaysField extends StatelessWidget {
  const _DaysField(this.controller, {required this.label, this.helper});

  final TextEditingController controller;
  final String label;
  final String? helper;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: controller,
    maxLength: 2,
    keyboardType: TextInputType.number,
    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
    decoration: InputDecoration(labelText: label, helperText: helper, helperMaxLines: 3, counterText: ''),
    validator: (text) => switch (int.tryParse(text ?? '') ?? 0) {
      >= 1 && <= 90 => null,
      _ => 'Indique entre 1 e 90 dias.',
    },
  );
}
