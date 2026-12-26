import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/devices/unlock_pattern.dart';
import '../../domain/workorders/work_order_rules.dart';
import '../providers.dart';
import '../strings.dart';
import 'pattern_grid.dart';

/// "PIN · guardado a 01/12/2026 (WO-0042)".
String codeDescription(WidgetRef ref, TechUnlockCode code) {
  final id = code.updatedInWo;
  // Without the number when that work order was deleted.
  final order = id == null ? null : ref.watch(workOrdersProvider).value?.find(id);
  return [
    '${TechStrings.codeTypes[code.type]} · guardado a ${PtFormat.date(WorkOrderRules.dayOf(code.updatedAt))}',
    if (order != null) '(${WorkOrderRules.number(order.value)})',
  ].join(' ');
}

/// The stored code, shown right away because the owner is confirming it with the client
/// (RF-TECH-75, 78). It cannot be selected or copied.
class StoredCode extends ConsumerWidget {
  const StoredCode(this.code, {super.key});

  final TechUnlockCode code;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(codeDescription(ref, code), textAlign: TextAlign.center),
      const SizedBox(height: 8),
      if (code.type == TechUnlockCodeType.pattern)
        PatternGrid(path: UnlockPattern.decode(code.value))
      else
        Text(code.value, style: Theme.of(context).textTheme.headlineMedium, textAlign: TextAlign.center),
      const SizedBox(height: 16),
      const Text('Ainda é este?', textAlign: TextAlign.center),
    ],
  );
}
