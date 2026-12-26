import 'dart:async';

import 'package:castros_core/castros_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'providers.dart';
import 'router.dart';
import 'routes.dart';

class TechApp extends ConsumerStatefulWidget {
  const TechApp({super.key});

  @override
  ConsumerState<TechApp> createState() => _TechAppState();
}

class _TechAppState extends ConsumerState<TechApp> {
  final _router = buildRouter();

  @override
  void initState() {
    super.initState();
    unawaited(_protectWindow(enabled: ref.read(securityProvider).flagSecure));
  }

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  Future<void> _protectWindow({required bool enabled}) async {
    try {
      await SecureWindow.set(enabled: enabled);
    } on PlatformException catch (error) {
      debugPrint('tech: FLAG_SECURE failed (${error.code})');
    }
  }

  @override
  Widget build(BuildContext context) {
    // A new session always starts on the home screen.
    ref.listen(ownerSessionProvider.select((s) => s.isActive), (wasActive, isActive) {
      if (wasActive == true && !isActive) _router.go(Routes.home);
    });
    ref.listen(
      securityProvider.select((security) => security.flagSecure),
      (_, enabled) => unawaited(_protectWindow(enabled: enabled)),
    );
    return CastrosApp(
      module: CastrosModule.tech,
      routerConfig: _router,
      biometricLock: ref.watch(securityProvider.select((security) => security.biometricLock)),
    );
  }
}
