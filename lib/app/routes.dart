import 'package:castros_contracts/castros_contracts.dart';

import '../domain/workorders/bench_filter.dart';

/// Paths of the app. Screens open each other by path, so no feature imports another.
abstract final class Routes {
  static const home = '/hoje';
  static const customizeHome = '/hoje/personalizar';

  static const bench = '/bancada';

  /// The bench over the current page, with only what [filter] or [status] says.
  static const workOrders = '/reparacoes';
  static String filteredWorkOrders(BenchFilter filter) => '$workOrders?so=${filter.name}';
  static String workOrdersIn(TechWorkOrderStatus status) => '$workOrders?estado=${status.name}';

  static const more = '/mais';
  static const settings = '/definicoes';

  static const clients = '/clientes';
  static const newClient = '/clientes/novo';
  static String client(String id) => '/clientes/ver/$id';
  static String editClient(String id) => '/clientes/editar/$id';
  static String referral(String id) => '/clientes/recomendacao/$id';

  static String newDevice(String clientId) => '/equipamentos/novo/$clientId';
  static String device(String id) => '/equipamentos/ver/$id';
  static String editDevice(String id) => '/equipamentos/editar/$id';
  static String unlockCode(String deviceId, {String? workOrderId}) =>
      '/equipamentos/codigo/$deviceId${workOrderId == null ? '' : '?wo=$workOrderId'}';

  static const intake = '/reparacoes/nova';
  static String newWorkOrder({String? clientId, String? deviceId}) =>
      Uri(path: intake, queryParameters: {'cliente': ?clientId, 'equipamento': ?deviceId}).toString();
  static String workOrder(String id) => '/reparacoes/ver/$id';
  static String editWorkOrder(String id) => '/reparacoes/editar/$id';
  static String quote(String id) => '/reparacoes/orcamento/$id';
  static String afterIntake(String id) => '/reparacoes/rececao/$id';
  static String photo(String orderId, String photoId) => '/reparacoes/fotografias/$orderId/$photoId';
  static const files = '/ficheiros';

  static const suppliers = '/fornecedores';
  static const newSupplier = '/fornecedores/novo';
  static String supplier(String id) => '/fornecedores/ver/$id';

  static const claims = '/reclamacoes';
  static String claim(String partId) => '$claims/ver/$partId';
  static String newClaim(String orderId, String partId) => '$claims/nova/$orderId/$partId';

  static const stock = '/stock';
  static String newLot({String? itemId}) =>
      Uri(path: '$stock/entrada', queryParameters: itemId == null ? null : {'artigo': itemId}).toString();
  static String stockItem(String id) => Uri(path: '$stock/ver', queryParameters: {'artigo': id}).toString();

  static const overheads = '/gastos';
  static String overheadsOf(YearMonth month) => '$overheads?mes=$month';
  static String newOverhead({bool isTool = false}) => '$overheads/novo${isTool ? '?tipo=ferramenta' : ''}';
  static String overhead(String id) => '$overheads/ver/$id';
  static const profit = '/lucro';
  static const referrals = '/recomendacoes';

  static const priceBook = '/precos';
  static String price(String id) => Uri(path: '$priceBook/ver', queryParameters: {'peca': id}).toString();
  static const pricing = '/definicoes/orcamentos';
  static const funding = '/definicoes/origens';
  static const alerts = '/definicoes/avisos';
  static const documents = '/definicoes/documentos';
}
