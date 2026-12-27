import 'dart:async';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/routes.dart';
import '../../app/strings.dart';
import '../../domain/home/home_card.dart';
import 'attention_card.dart';
import 'bench_card.dart';
import 'month_card.dart';
import 'referrals_card.dart';

/// "Hoje" (RF-TECH-90). Everything is worked out from what is already on the phone.
class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  static const _askedKey = 'tech.askedForReminders';

  @override
  void initState() {
    super.initState();
    ref.listenManual(alertsProvider, (_, alerts) {
      if (alerts != null && alerts.isNotEmpty) unawaited(_askForReminders());
    }, fireImmediately: true);
  }

  /// Once on each phone, with the first repair: later it is in the settings.
  Future<void> _askForReminders() async {
    final prefs = ref.read(sharedPreferencesProvider);
    if (prefs.getBool(_askedKey) ?? false) return;
    unawaited(prefs.setBool(_askedKey, true));
    final scheduler = ref.read(alertSchedulerProvider);
    if (!await scheduler.isAllowed()) await scheduler.requestPermission();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text("castro's tech"),
      actions: [
        PrivacyButton(
          isHidden: ref.watch(hideAmountsProvider),
          onPressed: ref.read(hideAmountsProvider.notifier).toggle,
        ),
        IconButton(
          icon: const Icon(Icons.tune),
          tooltip: TechStrings.customizeHome,
          onPressed: () => context.push(Routes.customizeHome),
        ),
      ],
    ),
    body: AsyncDocs<DocList<TechWorkOrder>>(
      value: ref.watch(workOrdersProvider),
      builder: (context, orders) => ListView(
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          InvalidNotice(orders.invalid),
          AttentionCard(orders),
          for (final (:card, :visible) in ref.watch(homeLayoutProvider))
            if (visible)
              switch (card) {
                HomeCard.bench => BenchCard(orders),
                HomeCard.month => MonthCard(orders),
                HomeCard.referrals => ReferralsCard(orders),
                HomeCard.shortcuts => const _Shortcuts(),
              },
          LastSyncText(ref.watch(lastSyncProvider)),
        ],
      ),
    ),
  );
}

class _Shortcuts extends StatelessWidget {
  const _Shortcuts();

  @override
  Widget build(BuildContext context) => HomeSection(
    title: 'Atalhos',
    children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Wrap(
          spacing: 8,
          children: [
            FilledButton.icon(
              onPressed: () => context.push(Routes.newWorkOrder()),
              icon: const Icon(Icons.add),
              label: const Text(TechStrings.newWorkOrder),
            ),
            OutlinedButton.icon(
              onPressed: () => context.push(Routes.newOverhead()),
              icon: const Icon(Icons.handyman_outlined),
              label: const Text('Novo gasto'),
            ),
          ],
        ),
      ),
    ],
  );
}
