import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'router.dart';

class TechApp extends ConsumerStatefulWidget {
  const TechApp({super.key});

  @override
  ConsumerState<TechApp> createState() => _TechAppState();
}

class _TechAppState extends ConsumerState<TechApp> {
  final _router = buildRouter();

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // A new session always starts on the home screen.
    ref.listen(ownerSessionProvider.select((s) => s.isActive), (wasActive, isActive) {
      if (wasActive == true && !isActive) _router.go(Routes.home);
    });
    // Biometric lock and FLAG_SECURE are optional in Tech and off by default (RF-TECH-59/60); the
    // switches in Definições arrive in R2 (tech/main.security).
    return CastrosApp(module: CastrosModule.tech, routerConfig: _router);
  }
}
