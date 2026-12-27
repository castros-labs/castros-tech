import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/strings.dart';
import '../../domain/home/home_card.dart';

/// Order and visibility of the cards of "Hoje" (RF-HUB-43).
class CustomizeHomePage extends ConsumerWidget {
  const CustomizeHomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => HomeLayoutPage(
    title: TechStrings.customizeHome,
    slots: ref.watch(homeLayoutProvider),
    nameOf: (card) => switch (card) {
      HomeCard.bench => 'Bancada',
      HomeCard.month => 'Este mês',
      HomeCard.referrals => TechStrings.referrals,
      HomeCard.shortcuts => 'Atalhos',
    },
    onChanged: ref.read(homeRepositoryProvider).saveLayout,
  );
}
