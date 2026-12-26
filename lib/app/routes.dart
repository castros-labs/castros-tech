/// Paths of the app. Screens open each other by path, so no feature imports another.
abstract final class Routes {
  static const home = clients;

  static const bench = '/bancada';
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
  static String unlockCode(String deviceId) => '/equipamentos/codigo/$deviceId';
}
