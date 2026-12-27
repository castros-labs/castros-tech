import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:castros_core/notifications.dart';
import 'package:castros_core/store.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/claims/claim_actions.dart';
import '../application/claims/claim_repository.dart';
import '../application/clients/client_actions.dart';
import '../application/clients/client_repository.dart';
import '../application/devices/device_actions.dart';
import '../application/devices/device_repository.dart';
import '../application/files/claim_files.dart';
import '../application/files/drive_files.dart';
import '../application/files/file_repository.dart';
import '../application/files/invoice_repository.dart';
import '../application/files/invoices.dart';
import '../application/files/order_files.dart';
import '../application/overhead/overhead_actions.dart';
import '../application/overhead/overhead_repository.dart';
import '../application/parts/closure_actions.dart';
import '../application/parts/part_actions.dart';
import '../application/payments/payment_actions.dart';
import '../application/price_book/price_book_actions.dart';
import '../application/price_book/price_book_repository.dart';
import '../application/quotes/quote_actions.dart';
import '../application/settings/settings_repository.dart';
import '../application/stock/stock_actions.dart';
import '../application/stock/stock_repository.dart';
import '../application/suppliers/supplier_actions.dart';
import '../application/suppliers/supplier_repository.dart';
import '../application/workorders/intake_actions.dart';
import '../application/workorders/numbering.dart';
import '../application/workorders/work_order_actions.dart';
import '../application/workorders/work_order_repository.dart';
import '../data/firestore/firestore_claim_repository.dart';
import '../data/firestore/firestore_client_repository.dart';
import '../data/firestore/firestore_device_repository.dart';
import '../data/firestore/firestore_file_repository.dart';
import '../data/firestore/firestore_invoice_repository.dart';
import '../data/firestore/firestore_overhead_repository.dart';
import '../data/firestore/firestore_price_book_repository.dart';
import '../data/firestore/firestore_settings_repository.dart';
import '../data/firestore/firestore_stock_repository.dart';
import '../data/firestore/firestore_supplier_repository.dart';
import '../data/firestore/firestore_work_order_repository.dart';
import '../data/firestore/tech_store.dart';
import '../data/pdf/pdf_renderer.dart';
import '../domain/files/invoice_rules.dart';
import '../domain/alerts/alert_rules.dart';
import '../domain/home/home_card.dart';
import '../domain/payments/funding_rules.dart';
import '../domain/pricing/pricing.dart';
import '../domain/workorders/work_order_rules.dart';
import 'photo_picker.dart';
import 'strings.dart';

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
final _priceBookRepositoryProvider = Provider<PriceBookRepository>(
  (ref) => FirestorePriceBookRepository(ref.watch(_storeProvider)),
);
final _supplierRepositoryProvider = Provider<SupplierRepository>(
  (ref) => FirestoreSupplierRepository(ref.watch(_storeProvider)),
);
final _stockRepositoryProvider = Provider<StockRepository>(
  (ref) => FirestoreStockRepository(ref.watch(_storeProvider)),
);
final _overheadRepositoryProvider = Provider<OverheadRepository>(
  (ref) => FirestoreOverheadRepository(ref.watch(_storeProvider)),
);
final _claimRepositoryProvider = Provider<ClaimRepository>(
  (ref) => FirestoreClaimRepository(ref.watch(_storeProvider)),
);
final _fileRepositoryProvider = Provider<FileRepository>((ref) => FirestoreFileRepository(ref.watch(_storeProvider)));
final _invoiceRepositoryProvider = Provider<InvoiceRepository>(
  (ref) => FirestoreInvoiceRepository(ref.watch(_storeProvider)),
);
final _settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => FirestoreSettingsRepository(ref.watch(_storeProvider)),
);

final homeRepositoryProvider = Provider<HomeRepository>((ref) {
  final store = ref.watch(_storeProvider);
  return FirestoreHomeRepository(store, commit: store.commit);
});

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
  (ref) => WorkOrderActions(ref.watch(_workOrderRepositoryProvider), _now, today, Random()),
);
final quoteActionsProvider = Provider<QuoteActions>(
  (ref) => QuoteActions(ref.watch(_workOrderRepositoryProvider), _now, today),
);
final paymentActionsProvider = Provider<PaymentActions>(
  (ref) => PaymentActions(ref.watch(_workOrderRepositoryProvider), _now, Random()),
);
final partActionsProvider = Provider<PartActions>(
  (ref) => PartActions(ref.watch(_workOrderRepositoryProvider), _now, today),
);
final closureActionsProvider = Provider<ClosureActions>(
  (ref) => ClosureActions(ref.watch(_workOrderRepositoryProvider), _now, today),
);
final stockActionsProvider = Provider<StockActions>(
  (ref) => StockActions(ref.watch(_stockRepositoryProvider), _now, today),
);
final overheadActionsProvider = Provider<OverheadActions>(
  (ref) => OverheadActions(ref.watch(_overheadRepositoryProvider), _now, today),
);
final claimActionsProvider = Provider<ClaimActions>(
  (ref) => ClaimActions(ref.watch(_claimRepositoryProvider), _now, today),
);
final supplierActionsProvider = Provider<SupplierActions>(
  (ref) => SupplierActions(ref.watch(_supplierRepositoryProvider)),
);
final priceBookActionsProvider = Provider<PriceBookActions>(
  (ref) => PriceBookActions(ref.watch(_priceBookRepositoryProvider), today),
);

final orderFilesProvider = Provider<OrderFiles>(
  (ref) => OrderFiles(
    ref.watch(_fileRepositoryProvider),
    ref.watch(_workOrderRepositoryProvider),
    ref.watch(driveUploadsProvider),
    const PdfRenderer(),
    _now,
    _driveFiles(ref),
  ),
);
final invoicesProvider = Provider<Invoices>(
  (ref) => Invoices(ref.watch(_invoiceRepositoryProvider), ref.watch(driveUploadsProvider), _now, _driveFiles(ref)),
);
final claimFilesProvider = Provider<ClaimFiles>(
  (ref) => ClaimFiles(ref.watch(_claimRepositoryProvider), ref.watch(driveUploadsProvider), _now, _driveFiles(ref)),
);
final videosOnTheWayProvider = StreamProvider.autoDispose<Set<String>>(
  (ref) => ref.watch(claimFilesProvider).watchOnTheWay(),
);
DriveFiles _driveFiles(Ref ref) => DriveFiles(
  ref.watch(driveUploadsProvider),
  ref.watch(_fileRepositoryProvider).orderExists,
  // The type only: a message can hold data.
  onError: (error) => debugPrint('tech: files failed (${error.runtimeType})'),
);
final photoPickerProvider = Provider<PhotoPicker>((ref) => PhotoPicker(ref.watch(sharedPreferencesProvider)));

final clientsProvider = StreamProvider<DocList<TechClient>>(
  (ref) => _perSession(ref, _clientRepositoryProvider, (r) => r.watchClients()),
);
final devicesProvider = StreamProvider<DocList<TechDevice>>(
  (ref) => _perSession(ref, _deviceRepositoryProvider, (r) => r.watchDevices()),
);
final workOrdersProvider = StreamProvider<DocList<TechWorkOrder>>(
  (ref) => _perSession(ref, _workOrderRepositoryProvider, (r) => r.watchWorkOrders()),
);

final suppliersProvider = StreamProvider<DocList<TechSupplier>>(
  (ref) => _perSession(ref, _supplierRepositoryProvider, (r) => r.watchSuppliers()),
);

final stockProvider = StreamProvider<DocList<TechStockItem>>(
  (ref) => _perSession(ref, _stockRepositoryProvider, (r) => r.watchItems()),
);

final overheadsProvider = StreamProvider<DocList<TechOverheadExpense>>(
  (ref) => _perSession(ref, _overheadRepositoryProvider, (r) => r.watchExpenses()),
);

/// Claims to the suppliers, the deleted ones too.
final claimsProvider = StreamProvider<DocList<TechClaim>>(
  (ref) => _perSession(ref, _claimRepositoryProvider, (r) => r.watchClaims()),
);

/// What castros-finance did with one of them, while its page is open.
final overheadEventsProvider = StreamProvider.autoDispose.family<DocList<BridgeEvent>, String>(
  (ref, id) => _perSession(ref, _overheadRepositoryProvider, (r) => r.watchEvents(id)),
);

/// Movements of one item of the stock, while its page is open.
final movementsProvider = StreamProvider.autoDispose.family<DocList<TechStockMovement>, String>(
  (ref, itemId) => _perSession(ref, _stockRepositoryProvider, (r) => r.watchMovements(itemId)),
);

/// Parts of one work order, while its page is open.
final partsProvider = StreamProvider.autoDispose.family<DocList<TechPart>, String>(
  (ref, orderId) => _perSession(ref, _workOrderRepositoryProvider, (r) => r.watchParts(orderId)),
);

/// Photos and PDFs of one work order, while its page is open.
final photosProvider = StreamProvider.autoDispose.family<DocList<TechPhoto>, String>(
  (ref, orderId) => _perSession(ref, _fileRepositoryProvider, (r) => r.watchPhotos(orderId)),
);
final documentsProvider = StreamProvider.autoDispose.family<DocList<TechDocument>, String>(
  (ref, orderId) => _perSession(ref, _fileRepositoryProvider, (r) => r.watchDocuments(orderId)),
);

/// Invoices of one work order, item of the stock or expense, while its page is open.
final invoicesOfProvider = StreamProvider.autoDispose.family<DocList<TechInvoice>, InvoiceOwner>(
  (ref, owner) => _perSession(ref, _invoiceRepositoryProvider, (r) => r.watch(owner)),
);

/// The small copy of a photo that stays on this phone.
final thumbProvider = FutureProvider.autoDispose.family<File?, String>(
  (ref, photoId) => ref.watch(orderFilesProvider).thumb(photoId),
);

/// What castros-finance did with the payments and purchases of one work order, while its page is open.
final bridgeEventsProvider = StreamProvider.autoDispose.family<DocList<BridgeEvent>, String>(
  (ref, orderId) => _perSession(ref, _workOrderRepositoryProvider, (r) => r.watchEvents(orderId)),
);
final priceBookProvider = StreamProvider<DocList<TechPriceBookEntry>>(
  (ref) => _perSession(ref, _priceBookRepositoryProvider, (r) => r.watchEntries()),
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

/// What the PDFs say about the owner. Null until something is filled in.
final documentSettingsProvider = Provider<TechDocumentSettings?>(
  (ref) => ref.watch(_settingsProvider).value?.documents,
);
final setDocumentsProvider = Provider<void Function(TechDocumentSettings documents)>(
  (ref) => ref.watch(_settingsRepositoryProvider).setDocuments,
);

/// What the PDFs of a work order need besides it.
final documentSourcesProvider = Provider.autoDispose.family<DocumentSources, String>(
  (ref, deviceId) =>
      (device: ref.watch(devicesProvider).value?.find(deviceId)?.value, settings: ref.watch(documentSettingsProvider)),
);

/// Sends what was waiting for the final number. Runs while something listens to it: the shell does.
final releaseProvider = Provider<void>((ref) {
  final orders = ref.watch(workOrdersProvider).value;
  final uploads = ref.watch(uploadsProvider).value;
  if (orders == null || uploads == null || uploads.every((upload) => upload.state != UploadState.blocked)) return;
  ref.watch(invoicesProvider).release(orders, uploads);
  ref.watch(claimFilesProvider).release(orders, uploads);
  final devices = ref.watch(devicesProvider).value;
  final settings = ref.watch(_settingsProvider);
  ref
      .watch(orderFilesProvider)
      .release(
        orders,
        uploads,
        // A PDF without the owner's phone would stay like that.
        devices == null || !settings.hasValue
            ? null
            : (order) => (device: devices.find(order.deviceId)?.value, settings: settings.value?.documents),
      );
});

/// Rules of the quotes: the defaults until the owner changes something.
final pricingProvider = Provider<TechPricing>((ref) => ref.watch(_settingsProvider).value?.pricing ?? Pricing.defaults);
final setPricingProvider = Provider<void Function(TechPricing pricing)>(
  (ref) => ref.watch(_settingsRepositoryProvider).setPricing,
);

/// Where the money goes to and comes from: the defaults until the owner changes something.
final fundingProvider = Provider<Funding>((ref) {
  final settings = ref.watch(_settingsProvider).value;
  return (
    sources: settings?.fundingSources ?? FundingRules.defaults.sources,
    methods: settings?.paymentMethodFunding ?? FundingRules.defaults.methods,
  );
});
final setFundingProvider = Provider<void Function(Funding funding)>(
  (ref) => ref.watch(_settingsRepositoryProvider).setFunding,
);

/// From how many days on something waits for too long: the defaults until the owner changes them.
final alertDaysProvider = Provider<TechAlerts>(
  (ref) => ref.watch(_settingsProvider).value?.alerts ?? AlertRules.defaults,
);
final setAlertDaysProvider = Provider<void Function(TechAlerts days)>(
  (ref) => ref.watch(_settingsRepositoryProvider).setAlerts,
);

final alertSchedulerProvider = Provider<AlertScheduler<AlertKind>>(
  (ref) => LocalAlertScheduler(
    app: 'tech',
    clearsResolved: true,
    channels: const {
      AlertKind.partOrderLate: (
        id: 'late',
        name: 'Encomendas atrasadas',
        description: 'Peças que já deviam ter chegado',
        icon: 'ic_stat_shipping',
      ),
      AlertKind.woStalled: (
        id: 'stalled',
        name: 'Reparações paradas',
        description: 'Há muitos dias no mesmo estado',
        icon: 'ic_stat_build',
      ),
      AlertKind.woReadyNotPicked: (
        id: 'ready',
        name: 'Prontas por levantar',
        description: 'Reparações prontas há vários dias',
        icon: 'ic_stat_build',
      ),
      AlertKind.woDeliveredUnpaid: (
        id: 'unpaid',
        name: 'Entregues por pagar',
        description: 'Reparações entregues com valor em falta',
        icon: 'ic_stat_payment',
      ),
      AlertKind.woClosedDepositToRefund: (
        id: 'deposit',
        name: 'Sinais por devolver',
        description: 'Reparações canceladas com sinal pago',
        icon: 'ic_stat_payment',
      ),
      AlertKind.claimStalled: (
        id: 'claims',
        name: 'Reclamações paradas',
        description: 'Reclamações ao fornecedor há muitos dias sem novidades',
        icon: 'ic_stat_shipping',
      ),
    },
  ),
);

/// Every notification that should be scheduled on this phone. Null while the work orders or the claims load.
final alertsProvider = Provider<List<Alert<AlertKind>>?>((ref) {
  final orders = ref.watch(workOrdersProvider).value;
  final claims = ref.watch(claimsProvider);
  if (orders == null || !claims.hasValue && !claims.hasError) return null;
  final today = ref.watch(todayProvider);
  final days = ref.watch(alertDaysProvider);
  return [
    ...AlertRules.reminders(orders.docs, today: today, days: days, titleOf: TechStrings.alert),
    ...AlertRules.claimReminders(
      claims.value?.docs ?? const [],
      today: today,
      days: days,
      numberOf: (woId) => switch (orders.find(woId)) {
        final order? => WorkOrderRules.number(order.value),
        null => null,
      },
      titleOf: TechStrings.alert,
    ),
  ];
});

final homeSettingsProvider = StreamProvider<HomeSettings>(
  (ref) => _perSession(ref, homeRepositoryProvider, (r) => r.watch()),
);
final homeLayoutProvider = Provider<List<HomeSlot<HomeCard>>>(
  (ref) => HomeLayout.resolve(HomeCard.values, ref.watch(homeSettingsProvider).value?.layout),
);
final lastSyncProvider = Provider<LastSync>(
  (ref) => watchLastSync(
    ref,
    key: 'tech.lastSync',
    synced: ref.watch(homeSettingsProvider.select((settings) => settings.value?.fromServer ?? false)),
  ),
);

/// The eye of "Hoje". A client can be in front of the phone, so the amounts are hidden whenever the app
/// opens or comes back.
final hideAmountsProvider = NotifierProvider<HideAmounts, bool>(HideAmounts.new);

class HideAmounts extends Notifier<bool> {
  @override
  bool build() {
    ref.watch(ownerSessionProvider.select((session) => session.isActive));
    // Before Android takes the picture for the list of recent apps.
    final lifecycle = AppLifecycleListener(onInactive: () => state = true);
    ref.onDispose(lifecycle.dispose);
    return true;
  }

  void toggle() => state = !state;
}

final writeErrorsProvider = StreamProvider<String>(
  (ref) => ref
      .watch(_storeProvider)
      .writeErrors
      .map(
        (code) => switch (code) {
          FirestoreWorkOrderRepository.eventRefused => TechStrings.eventRefused,
          FirestoreWorkOrderRepository.stockRefused => TechStrings.stockRefused,
          FirestoreOverheadRepository.refused || FirestoreClaimRepository.refused => TechStrings.eventRefused,
          FirestoreClaimRepository.stockRefused => TechStrings.claimStockRefused,
          _ => CoreStrings.writeRefused,
        },
      ),
);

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
