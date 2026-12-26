import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/strings.dart';
import '../../app/widgets/stored_code.dart';
import '../../app/widgets/unlock_code_fields.dart';
import '../../application/workorders/intake_actions.dart';
import '../../domain/workorders/work_order_rules.dart';

typedef CodeAnswer = ({IntakeCode code, String? note});

/// The unlock code (RF-TECH-74, 75), after the warning of a possible warranty (RF-TECH-05, 78).
class CodeStep extends StatefulWidget {
  const CodeStep({
    super.key,
    required this.title,
    required this.stored,
    required this.warranty,
    required this.onOpenWarranty,
    required this.onDone,
  });

  final String title;
  final TechUnlockCode? stored;

  /// The delivered work order that still covers this device.
  final Doc<TechWorkOrder>? warranty;
  final ValueChanged<String> onOpenWarranty;
  final ValueChanged<CodeAnswer> onDone;

  @override
  State<CodeStep> createState() => _CodeStepState();
}

enum _Question { warranty, isNeeded, isSame, code }

class _CodeStepState extends State<CodeStep> {
  final _fields = GlobalKey<UnlockCodeFieldsState>();
  late _Question _question = widget.warranty != null ? _Question.warranty : _afterWarranty;

  _Question get _afterWarranty => widget.stored == null ? _Question.code : _Question.isSame;

  void _ask(_Question question) => setState(() => _question = question);
  void _done(IntakeCode code, {String? note}) => widget.onDone((code: code, note: note));

  @override
  Widget build(BuildContext context) {
    final title = '${widget.title} · Código';
    final (warranty, stored) = (widget.warranty, widget.stored);
    if (_question == _Question.warranty && warranty != null) {
      final number = WorkOrderRules.number(warranty.value);
      return _Choices(
        title: title,
        choices: [
          (label: 'Abrir $number', onTap: () => widget.onOpenWarranty(warranty.id)),
          (label: 'Criar outra WO', onTap: () => _ask(_Question.isNeeded)),
        ],
        children: [
          const Icon(Icons.verified_user_outlined, size: 40),
          const SizedBox(height: 16),
          Text(
            TechStrings.possibleWarranty(warranty.value),
            style: Theme.of(context).textTheme.titleLarge,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            'Garantia até ${PtFormat.date(warranty.value.repairWarranty.until!)}. Se for a mesma avaria, abra essa '
            'reparação e passe-a a Em Garantia.',
            textAlign: TextAlign.center,
          ),
        ],
      );
    }
    if (_question == _Question.isNeeded) {
      return _Choices(
        title: title,
        choices: [
          (label: 'Sim', onTap: () => _ask(_afterWarranty)),
          (label: 'Não', onTap: () => _done(const NoCode(), note: TechStrings.codeNotNeeded)),
        ],
        children: [
          Text(TechStrings.isCodeNeeded, style: Theme.of(context).textTheme.titleLarge, textAlign: TextAlign.center),
        ],
      );
    }
    if (_question == _Question.isSame && stored != null) {
      return _Choices(
        title: title,
        choices: [
          (label: 'Sim', onTap: () => _done(const KeepCode())),
          (label: 'Alterar', onTap: () => _ask(_Question.code)),
          (label: 'Remover', onTap: () => _done(const RemoveCode())),
        ],
        children: [StoredCode(stored)],
      );
    }
    return FormScaffold(
      title: title,
      action: 'Continuar',
      onAction: () {
        if (_fields.currentState!.validated() case final code?) _done(SetCode(code));
      },
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          UnlockCodeFields(key: _fields),
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: () => _done(stored == null ? const NoCode() : const KeepCode()),
            child: Text(stored == null ? 'Sem código' : 'Manter o código guardado'),
          ),
        ],
      ),
    );
  }
}

/// A question with its answers as buttons, the first one highlighted.
class _Choices extends StatelessWidget {
  const _Choices({required this.title, required this.children, required this.choices});

  final String title;
  final List<Widget> children;
  final List<({String label, VoidCallback onTap})> choices;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Column(children: children),
        const SizedBox(height: 32),
        for (final (index, choice) in choices.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: index == 0
                ? FilledButton(onPressed: choice.onTap, child: Text(choice.label))
                : OutlinedButton(onPressed: choice.onTap, child: Text(choice.label)),
          ),
      ],
    ),
  );
}
