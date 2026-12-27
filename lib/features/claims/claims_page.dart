import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/routes.dart';
import '../../app/strings.dart';
import '../../app/widgets/section_title.dart';
import '../../domain/alerts/alert_rules.dart';
import '../../domain/claims/claim_rules.dart';
import '../../domain/workorders/work_order_rules.dart';

/// Every claim, the ones to solve first (RF-TECH-86).
class ClaimsPage extends ConsumerWidget {
  const ClaimsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text(TechStrings.claims)),
    body: AsyncDocs(
      value: ref.watch(claimsProvider),
      builder: (context, claims) {
        final current = [...claims.docs.where((claim) => claim.value.deletedAt == null)]
          ..sort((a, b) => ClaimRules.lastStepOn(a.value).compareTo(ClaimRules.lastStepOn(b.value)));
        final open = [...current.where((claim) => ClaimRules.isOpen(claim.value))];
        final solved = [...current.reversed.where((claim) => !ClaimRules.isOpen(claim.value))];
        if (current.isEmpty && claims.invalid == 0) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Text(
                'Sem reclamações. Para abrir uma, use o menu da peça na reparação.',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }
        return ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            InvalidNotice(claims.invalid),
            if (open.isNotEmpty) SectionTitle('Por resolver · ${open.length}'),
            for (final claim in open) _ClaimTile(claim),
            if (solved.isNotEmpty) SectionTitle('Resolvidas · ${solved.length}'),
            for (final claim in solved) _ClaimTile(claim),
          ],
        );
      },
    ),
  );
}

class _ClaimTile extends ConsumerWidget {
  const _ClaimTile(this.claim);

  final Doc<TechClaim> claim;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final TechClaim(:woId, :partName, :supplierName, :status) = claim.value;
    final order = ref.watch(workOrdersProvider).value?.find(woId)?.value;
    final day = ref.watch(todayProvider);
    final isStalled = AlertRules.isStalled(claim.value, today: day, days: ref.watch(alertDaysProvider));
    final ago = TechStrings.daysAgo(ClaimRules.lastStepOn(claim.value).daysUntil(day));
    final cost = ClaimRules.cost(claim.value);
    return ListTile(
      title: Text(partName),
      subtitle: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text:
                  '${[if (order != null) WorkOrderRules.number(order), supplierName].join(' · ')}\n'
                  '${TechStrings.claimStatuses[status]} · ',
            ),
            TextSpan(
              text: isStalled ? 'parada $ago' : ago,
              style: isStalled
                  ? TextStyle(color: Theme.of(context).colorScheme.error, fontWeight: FontWeight.w600)
                  : null,
            ),
            if (!cost.isZero) TextSpan(text: '\n${claimCost(cost)}'),
          ],
        ),
      ),
      isThreeLine: true,
      trailing: claim.pending ? const PendingIcon() : const Icon(Icons.chevron_right),
      onTap: () => context.push(Routes.claim(claim.id)),
    );
  }
}

/// "Custou 4,50 €", or what was recovered.
String claimCost(Money cost) =>
    cost.isNegative ? 'Recuperou ${PtFormat.money(-cost)}' : 'Custou ${PtFormat.money(cost)}';
