import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/widgets/missing_page.dart';
import '../../domain/workorders/work_order_rules.dart';
import 'document_section.dart';
import 'photo_section.dart';

/// Last step of the intake, all optional: photos of the damage and the receipt for the client. The work
/// order is already stored, so nothing is lost if Android closes the app while the camera is open.
class AfterIntakePage extends ConsumerWidget {
  const AfterIntakePage(this.id, {super.key});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) => AsyncDocs(
    value: ref.watch(workOrdersProvider),
    builder: (context, orders) {
      final order = orders.find(id);
      if (order == null) return const MissingPage('Esta reparação já não existe.');
      return FormScaffold(
        title: '${WorkOrderRules.number(order.value)} criada',
        action: 'Concluir',
        onAction: () => context.pop(),
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            PhotoSection(order),
            DocumentSection(order, kinds: const [TechDocumentKind.intakeReceipt]),
          ],
        ),
      );
    },
  );
}
