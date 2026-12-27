import 'dart:async';

import 'package:castros_contracts/castros_contracts.dart';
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

  /// What a notification opens, tapped before there was a session.
  String? _tapped;
  bool _isRecovered = false;

  @override
  void initState() {
    super.initState();
    _taps = ref.read(alertSchedulerProvider).taps.listen((target) {
      _tapped = target.kind == AlertKind.claimStalled ? Routes.claim(target.id) : Routes.workOrder(target.id);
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
    final route = _tapped;
    // Right after the start, "Hoje" is not there yet: the listener calls again.
    if (route == null || _router.routerDelegate.currentConfiguration.isEmpty) return;
    _tapped = null;
    unawaited(_router.push(route));
  }

  void _syncAlerts(List<Alert<AlertKind>>? alerts) {
    if (alerts == null || !ref.read(ownerSessionProvider).isActive) return;
    unawaited(ref.read(alertSchedulerProvider).sync(alerts));
  }

  /// A photo taken while Android had closed the app (RF-TECH-34).
  Future<void> _recoverPhotos(DocList<TechWorkOrder> orders) async {
    if (_isRecovered) return;
    _isRecovered = true;
    final files = ref.read(orderFilesProvider);
    final lost = await ref.read(photoPickerProvider).lost();
    final order = orders.find(lost?.orderId);
    if (lost == null || order == null) return;
    await files.addPhotos(order, lost.shots, lost.kind);
    if (mounted) unawaited(_router.push(Routes.workOrder(order.id)));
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
        unawaited(ref.read(driveUploadsProvider).resume());
        WidgetsBinding.instance.addPostFrameCallback((_) => _openTapped());
      }
    });
    ref.listen(ownerSessionProvider.select((s) => s.status), (_, status) {
      if (status == SessionStatus.signedOut || status == SessionStatus.noAccess) {
        unawaited(ref.read(alertSchedulerProvider).clear());
      }
    });
    ref.listen(alertsProvider, (_, alerts) => _syncAlerts(alerts));
    ref.listen(workOrdersProvider, (_, orders) {
      if (orders.value case final orders?) unawaited(_recoverPhotos(orders));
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
