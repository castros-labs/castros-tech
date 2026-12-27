import 'package:castros_contracts/castros_contracts.dart';
import 'package:go_router/go_router.dart';

import '../domain/workorders/bench_filter.dart';
import '../features/bench/bench_page.dart';
import '../features/claims/claim_form_page.dart';
import '../features/claims/claim_page.dart';
import '../features/claims/claims_page.dart';
import '../features/clients/client_form_page.dart';
import '../features/clients/client_page.dart';
import '../features/clients/clients_page.dart';
import '../features/clients/referral_page.dart';
import '../features/consumables_tools/overhead_page.dart';
import '../features/consumables_tools/overheads_page.dart';
import '../features/devices/device_form_page.dart';
import '../features/devices/device_page.dart';
import '../features/devices/unlock_code_page.dart';
import '../features/files/files_page.dart';
import '../features/home/customize_home_page.dart';
import '../features/home/home_page.dart';
import '../features/intake/intake_page.dart';
import '../features/more/more_page.dart';
import '../features/price_book/price_book_page.dart';
import '../features/price_book/price_page.dart';
import '../features/profit/profit_page.dart';
import '../features/quote/quote_page.dart';
import '../features/referrals/referrals_page.dart';
import '../features/settings/alerts_page.dart';
import '../features/settings/documents_page.dart';
import '../features/settings/funding_page.dart';
import '../features/settings/pricing_page.dart';
import '../features/settings/settings_page.dart';
import '../features/stock/lot_page.dart';
import '../features/stock/stock_item_page.dart';
import '../features/stock/stock_page.dart';
import '../features/suppliers/supplier_page.dart';
import '../features/suppliers/suppliers_page.dart';
import '../features/workorders/after_intake_page.dart';
import '../features/workorders/photo_page.dart';
import '../features/workorders/work_order_form_page.dart';
import '../features/workorders/work_order_page.dart';
import 'routes.dart';
import 'shell.dart';

/// The router sits under the biometric lock and the owner gate (castros_core), so no route is
/// reachable without an active owner session.
GoRouter buildRouter() => GoRouter(
  initialLocation: Routes.home,
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigation) => AppShell(navigation),
      branches: [
        StatefulShellBranch(
          routes: [GoRoute(path: Routes.home, builder: (context, state) => const HomePage())],
        ),
        StatefulShellBranch(
          routes: [GoRoute(path: Routes.bench, builder: (context, state) => const BenchPage())],
        ),
        StatefulShellBranch(
          routes: [GoRoute(path: Routes.clients, builder: (context, state) => const ClientsPage())],
        ),
        StatefulShellBranch(
          routes: [GoRoute(path: Routes.stock, builder: (context, state) => const StockPage())],
        ),
        StatefulShellBranch(
          routes: [GoRoute(path: Routes.more, builder: (context, state) => const MorePage())],
        ),
      ],
    ),
    GoRoute(path: Routes.customizeHome, builder: (context, state) => const CustomizeHomePage()),
    GoRoute(
      path: Routes.workOrders,
      builder: (context, state) => BenchPage(
        filter: BenchFilter.values.asNameMap()[state.uri.queryParameters['so']],
        status: TechWorkOrderStatus.values.asNameMap()[state.uri.queryParameters['estado']],
      ),
    ),
    GoRoute(
      path: Routes.intake,
      builder: (context, state) => IntakePage(
        clientId: state.uri.queryParameters['cliente'],
        deviceId: state.uri.queryParameters['equipamento'],
      ),
    ),
    GoRoute(path: Routes.workOrder(':id'), builder: (context, state) => WorkOrderPage(state.pathParameters['id']!)),
    GoRoute(
      path: Routes.editWorkOrder(':id'),
      builder: (context, state) => WorkOrderFormPage(state.pathParameters['id']!),
    ),
    GoRoute(path: Routes.afterIntake(':id'), builder: (context, state) => AfterIntakePage(state.pathParameters['id']!)),
    GoRoute(
      path: Routes.photo(':id', ':photo'),
      builder: (context, state) => PhotoPage(state.pathParameters['id']!, state.pathParameters['photo']!),
    ),
    GoRoute(path: Routes.files, builder: (context, state) => const FilesPage()),
    GoRoute(path: Routes.quote(':id'), builder: (context, state) => QuotePage(state.pathParameters['id']!)),
    GoRoute(
      path: '${Routes.stock}/entrada',
      builder: (context, state) => LotPage(itemId: state.uri.queryParameters['artigo']),
    ),
    GoRoute(
      path: '${Routes.stock}/ver',
      builder: (context, state) => StockItemPage(state.uri.queryParameters['artigo'] ?? ''),
    ),
    GoRoute(path: Routes.referrals, builder: (context, state) => const ReferralsPage()),
    GoRoute(path: Routes.profit, builder: (context, state) => const ProfitPage()),
    GoRoute(
      path: Routes.overheads,
      builder: (context, state) => OverheadsPage(month: state.uri.queryParameters['mes']),
    ),
    GoRoute(
      path: '${Routes.overheads}/novo',
      builder: (context, state) => OverheadPage(isTool: state.uri.queryParameters['tipo'] == 'ferramenta'),
    ),
    GoRoute(
      path: Routes.overhead(':id'),
      builder: (context, state) => OverheadPage(id: state.pathParameters['id']),
    ),
    GoRoute(path: Routes.priceBook, builder: (context, state) => const PriceBookPage()),
    GoRoute(
      path: '${Routes.priceBook}/ver',
      builder: (context, state) => PricePage(state.uri.queryParameters['peca'] ?? ''),
    ),
    GoRoute(path: Routes.suppliers, builder: (context, state) => const SuppliersPage()),
    GoRoute(path: Routes.newSupplier, builder: (context, state) => const SupplierPage()),
    GoRoute(
      path: Routes.supplier(':id'),
      builder: (context, state) => SupplierPage(id: state.pathParameters['id']),
    ),
    GoRoute(path: Routes.claims, builder: (context, state) => const ClaimsPage()),
    GoRoute(path: Routes.claim(':id'), builder: (context, state) => ClaimPage(state.pathParameters['id']!)),
    GoRoute(
      path: Routes.newClaim(':order', ':part'),
      builder: (context, state) => ClaimFormPage(state.pathParameters['order']!, state.pathParameters['part']!),
    ),
    GoRoute(path: Routes.pricing, builder: (context, state) => const PricingPage()),
    GoRoute(path: Routes.funding, builder: (context, state) => const FundingPage()),
    GoRoute(path: Routes.alerts, builder: (context, state) => const AlertsPage()),
    GoRoute(path: Routes.documents, builder: (context, state) => const DocumentsPage()),
    GoRoute(path: Routes.settings, builder: (context, state) => const SettingsPage()),
    GoRoute(path: Routes.newClient, builder: (context, state) => const ClientFormPage()),
    GoRoute(path: Routes.client(':id'), builder: (context, state) => ClientPage(state.pathParameters['id']!)),
    GoRoute(
      path: Routes.editClient(':id'),
      builder: (context, state) => ClientFormPage(id: state.pathParameters['id']),
    ),
    GoRoute(path: Routes.referral(':id'), builder: (context, state) => ReferralPage(state.pathParameters['id']!)),
    GoRoute(
      path: Routes.newDevice(':client'),
      builder: (context, state) => DeviceFormPage(clientId: state.pathParameters['client']),
    ),
    GoRoute(path: Routes.device(':id'), builder: (context, state) => DevicePage(state.pathParameters['id']!)),
    GoRoute(
      path: Routes.editDevice(':id'),
      builder: (context, state) => DeviceFormPage(id: state.pathParameters['id']),
    ),
    GoRoute(
      path: Routes.unlockCode(':id'),
      builder: (context, state) =>
          UnlockCodePage(state.pathParameters['id']!, workOrderId: state.uri.queryParameters['wo']),
    ),
  ],
);
