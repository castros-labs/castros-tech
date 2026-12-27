import 'dart:async';

import 'package:castros_core/castros_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/alerts/alert_rules.dart';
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
  late final StreamSubscription<AlertTarget<AlertKind>> _taps;

  /// Work order of a notification, tapped before there was a session.
  String? _tapped;

  @override
  void initState() {
    super.initState();
    _taps = ref.read(alertSchedulerProvider).taps.listen((target) {
      _tapped = target.id;
      if (ref.read(ownerSessionProvider).isActive) _openTapped();
    });
    _router.routerDelegate.addListener(_openTapped);
    unawaited(_protectWindow(enabled: ref.read(securityProvider).flagSecure));
  }

  @override
  void dispose() {
    unawaited(_taps.cancel());
    _router.dispose();
    super.dispose();
  }

  /// Over what is on screen, so that "back" returns to it. The biometric lock stays above the router:
  /// nothing shows before it is unlocked.
  void _openTapped() {
    final id = _tapped;
    // Right after the start, "Hoje" is not there yet: the listener calls again.
    if (id == null || _router.routerDelegate.currentConfiguration.isEmpty) return;
    _tapped = null;
    unawaited(_router.push(Routes.workOrder(id)));
  }

  void _syncAlerts(List<Alert<AlertKind>>? alerts) {
    if (alerts == null || !ref.read(ownerSessionProvider).isActive) return;
    unawaited(ref.read(alertSchedulerProvider).sync(alerts));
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
      if (isActive) {
        _syncAlerts(ref.read(alertsProvider));
        WidgetsBinding.instance.addPostFrameCallback((_) => _openTapped());
      }
    });
    ref.listen(ownerSessionProvider.select((s) => s.status), (_, status) {
      if (status == SessionStatus.signedOut || status == SessionStatus.noAccess) {
        unawaited(ref.read(alertSchedulerProvider).clear());
      }
    });
    ref.listen(alertsProvider, (_, alerts) => _syncAlerts(alerts));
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
