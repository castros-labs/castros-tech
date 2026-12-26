import 'dart:async';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:castros_core/store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/clients/client_actions.dart';
import '../application/clients/client_repository.dart';
import '../application/devices/device_actions.dart';
import '../application/devices/device_repository.dart';
import '../application/settings/settings_repository.dart';
import '../application/workorders/intake_actions.dart';
import '../application/workorders/numbering.dart';
import '../application/workorders/work_order_actions.dart';
import '../application/workorders/work_order_repository.dart';
import '../data/firestore/firestore_client_repository.dart';
import '../data/firestore/firestore_device_repository.dart';
import '../data/firestore/firestore_settings_repository.dart';
import '../data/firestore/firestore_work_order_repository.dart';
import '../data/firestore/tech_store.dart';

/// Composition root: the only place that knows which repositories are used.
final _storeProvider = Provider<TechStore>((ref) {
  final store = TechStore(marks: sessionSyncMarks(ref, CastrosModule.tech));
  ref.onDispose(store.dispose);
  return store;
});
final _clientRepositoryProvider = Provider<ClientRepository>(
  (ref) => FirestoreClientRepository(ref.watch(_storeProvider)),
);
final _deviceRepositoryProvider = Provider<DeviceRepository>(
  (ref) => FirestoreDeviceRepository(ref.watch(_storeProvider)),
);
final _workOrderRepositoryProvider = Provider<WorkOrderRepository>(
  (ref) => FirestoreWorkOrderRepository(ref.watch(_storeProvider)),
);
final _settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => FirestoreSettingsRepository(ref.watch(_storeProvider)),
);

/// The device's calendar date. The phone is assumed to be in Portugal.
LisbonDate today() {
  final now = DateTime.now();
  return LisbonDate(now.year, now.month, now.day);
}

DateTime _now() => DateTime.now().toUtc();

final clientActionsProvider = Provider<ClientActions>(
  (ref) => ClientActions(ref.watch(_clientRepositoryProvider), _now),
);
final deviceActionsProvider = Provider<DeviceActions>(
  (ref) => DeviceActions(ref.watch(_deviceRepositoryProvider), _now),
);
final intakeActionsProvider = Provider<IntakeActions>(
  (ref) => IntakeActions(ref.watch(_workOrderRepositoryProvider), _now),
);
final workOrderActionsProvider = Provider<WorkOrderActions>(
  (ref) => WorkOrderActions(ref.watch(_workOrderRepositoryProvider), _now, today),
);

final clientsProvider = StreamProvider<DocList<TechClient>>(
  (ref) => _perSession(ref, _clientRepositoryProvider, (r) => r.watchClients()),
);
final devicesProvider = StreamProvider<DocList<TechDevice>>(
  (ref) => _perSession(ref, _deviceRepositoryProvider, (r) => r.watchDevices()),
);
final workOrdersProvider = StreamProvider<DocList<TechWorkOrder>>(
  (ref) => _perSession(ref, _workOrderRepositoryProvider, (r) => r.watchWorkOrders()),
);

/// Number of the next work order, asked to the server each time the settings open.
final nextNumberProvider = FutureProvider.autoDispose<int?>(
  (ref) => ref.watch(workOrderActionsProvider).nextNumber(),
  retry: (_, _) => null,
);

/// Runs while something listens to it: the shell does.
final numberingProvider = Provider<void>((ref) {
  final numbering = Numbering(
    ref.watch(_workOrderRepositoryProvider),
    // The type only: a message can hold data.
    onError: (error) => debugPrint('tech: numbering failed (${error.runtimeType})'),
  );
  ref
    ..onDispose(numbering.dispose)
    ..listen(workOrdersProvider, (_, orders) {
      if (orders.hasValue && !orders.isLoading) numbering.update(orders.requireValue);
    }, fireImmediately: true);
});
final _settingsProvider = StreamProvider<TechSettings>(
  (ref) => _perSession(ref, _settingsRepositoryProvider, (r) => r.watchSettings()),
);
final writeErrorsProvider = StreamProvider<String>((ref) => ref.watch(_storeProvider).writeErrors);

/// Optional protection (RF-TECH-59, 60). `tech/main.security`, with a copy on this phone: the app is
/// locked as soon as it opens, before there is a session or a connection.
final securityProvider = NotifierProvider<SecurityController, TechSecurity>(SecurityController.new);

class SecurityController extends Notifier<TechSecurity> {
  static const _lockKey = 'tech.biometricLock';
  static const _secureKey = 'tech.flagSecure';
  static const _off = TechSecurity(biometricLock: false, flagSecure: false);

  @override
  TechSecurity build() {
    ref
      ..listen(_settingsProvider, (_, settings) {
        if (settings.hasValue && !settings.isLoading) _keep(settings.requireValue.security ?? _off);
      })
      // Nothing is left to protect, and the next account has its own settings.
      ..listen(ownerSessionProvider.select((session) => session.status), (_, status) {
        if (status == SessionStatus.signedOut) _keep(_off);
      });
    final prefs = ref.watch(sharedPreferencesProvider);
    return TechSecurity(
      biometricLock: prefs.getBool(_lockKey) ?? false,
      flagSecure: prefs.getBool(_secureKey) ?? false,
    );
  }

  void set(TechSecurity security) {
    _keep(security);
    ref.read(_settingsRepositoryProvider).setSecurity(security);
  }

  void _keep(TechSecurity security) {
    final prefs = ref.read(sharedPreferencesProvider);
    unawaited(prefs.setBool(_lockKey, security.biometricLock));
    unawaited(prefs.setBool(_secureKey, security.flagSecure));
    state = security;
  }
}

Stream<T> _perSession<T, R>(Ref ref, Provider<R> repository, Stream<T> Function(R repository) watch) {
  final active = ref.watch(ownerSessionProvider.select((session) => session.isActive));
  return active ? watch(ref.watch(repository)) : const Stream.empty();
}
