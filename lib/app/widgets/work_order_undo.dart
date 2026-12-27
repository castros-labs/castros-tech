import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/refusal.dart';
import '../../domain/parts/part_rules.dart';
import '../../domain/workorders/work_order_rules.dart';
import '../providers.dart';
import '../strings.dart';

/// "Desfazer" after a change of state. It outlives the page, so it keeps nothing of it.
void offerUndo(BuildContext context, String id, {required TechWorkOrder before, required WorkOrderOutcome outcome}) {
  final container = ProviderScope.containerOf(context, listen: false);
  final messenger = ScaffoldMessenger.of(context);
  final after = outcome.order;
  showUndo(context, '${WorkOrderRules.number(after)}: ${TechStrings.statuses[after.status]}', () {
    try {
      container
          .read(workOrderActionsProvider)
          .undo(
            container.read(workOrdersProvider).value?.find(id),
            before: before,
            outcome: outcome,
            items: container.read(stockProvider).value,
          );
    } on RefusedException catch (refused) {
      messenger.showSnackBar(SnackBar(content: Text(TechStrings.refusal(refused.refusal))));
    }
  });
}
