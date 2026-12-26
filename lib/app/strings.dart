import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';

import '../domain/refusal.dart';

/// Texts used by more than one screen (docs/07-seed-data.md).
abstract final class TechStrings {
  static const save = 'Guardar';
  static const edit = 'Editar';
  static const delete = 'Eliminar';
  static const required = 'Preencha este campo.';
  static const noPersonalData = 'Não escreva aqui dados pessoais do cliente.';

  static String refusal(Refusal refusal) => switch (refusal) {
    Refusal.recommendsItself => 'Um cliente não pode recomendar-se a si próprio.',
    Refusal.clientHasWorkOrders => 'Este cliente tem reparações registadas e não pode ser eliminado.',
    Refusal.clientRecommendedOthers => 'Este cliente recomendou outros e não pode ser eliminado.',
    Refusal.deviceHasWorkOrders => 'Este equipamento tem reparações registadas e não pode ser eliminado.',
    Refusal.needsConnection => 'Sem ligação. Ligue-se à internet e tente novamente.',
    Refusal.statusChange => 'Esta mudança de estado já não é possível.',
    Refusal.workOrderChanged => 'A reparação foi alterada entretanto.',
    Refusal.workOrderInProgress => 'Esta reparação já avançou e não pode ser eliminada. Conclua-a como cancelada.',
    Refusal.numberingStarted => 'A numeração já começou e não pode ser alterada.',
  };

  static const categories = {
    DeviceCategory.phone: 'Telemóvel',
    DeviceCategory.laptop: 'Portátil',
    DeviceCategory.desktop: 'Desktop',
    DeviceCategory.tablet: 'Tablet',
    DeviceCategory.smartwatch: 'Smartwatch',
    DeviceCategory.console: 'Consola',
    DeviceCategory.accessory: 'Acessório',
    DeviceCategory.other: 'Outros',
  };

  static String deviceName(TechDevice device) => [?device.brand, ?device.model].join(' ');
  static String snapshotName(TechDeviceSnapshot device) => [?device.brand, ?device.model].join(' ');

  static const newWorkOrder = 'Nova WO';

  static const isCodeNeeded = 'É necessário o código de desbloqueio para verificar a anomalia?';
  static const codeNotNeeded = 'Código de desbloqueio não necessário para verificar a anomalia.';

  static const statuses = {
    TechWorkOrderStatus.received: 'Receção',
    TechWorkOrderStatus.diagnosing: 'Em Diagnóstico',
    TechWorkOrderStatus.awaitingApproval: 'Aguarda Aprovação',
    TechWorkOrderStatus.awaitingParts: 'Aguarda Peças',
    TechWorkOrderStatus.awaitingRepair: 'Aguarda Reparação',
    TechWorkOrderStatus.repairing: 'Em Reparação',
    TechWorkOrderStatus.ready: 'Pronta',
    TechWorkOrderStatus.delivered: 'Entregue',
    TechWorkOrderStatus.closed: 'Concluída',
    TechWorkOrderStatus.inWarranty: 'Em Garantia',
  };

  static const closureReasons = {
    TechClosureReason.quoteDeclined: 'O cliente recusou o orçamento',
    TechClosureReason.noRepairPossible: 'Sem reparação possível',
    TechClosureReason.partUnavailable: 'Peça indisponível',
    TechClosureReason.clientGaveUp: 'O cliente desistiu',
    TechClosureReason.other: 'Outro motivo',
  };

  static String closure(TechClosure closure) => 'Cancelada: ${closure.note ?? closureReasons[closure.reason]!}';

  /// "hoje", "há 1 dia", "há 16 dias".
  static String daysAgo(int days) => switch (days) {
    <= 0 => 'hoje',
    1 => 'há 1 dia',
    _ => 'há $days dias',
  };

  static String possibleWarranty(TechWorkOrder order) =>
      'Possível garantia: ${order.woNumber ?? order.provisionalNumber}';

  /// Message to a client whose device can be picked up. The owner sends it.
  static String readyMessage(TechWorkOrder order) {
    // Back from a warranty return, that price was already of the first delivery.
    final price = order.deliveredOn == null ? order.finalPriceCents : null;
    return [
      'Olá ${order.clientSnapshot.name}! O ${snapshotName(order.deviceSnapshot)} já está pronto',
      '(${order.woNumber ?? order.provisionalNumber}).',
      if (price != null) 'Valor: ${PtFormat.money(price)}.',
      'Quando der jeito, combinamos a entrega.',
    ].join(' ');
  }

  static const codeTypes = {
    TechUnlockCodeType.pin: 'PIN',
    TechUnlockCodeType.password: 'Palavra-passe',
    TechUnlockCodeType.pattern: 'Padrão',
  };

  static const referralSources = {
    TechReferralSource.client: 'Um cliente',
    TechReferralSource.person: 'Outra pessoa',
    TechReferralSource.socialMedia: 'Redes sociais',
    TechReferralSource.search: 'Pesquisa na internet',
    TechReferralSource.businessCard: 'Cartão de visita',
    TechReferralSource.site: 'Site',
    TechReferralSource.walkIn: 'Passou na rua / montra',
    TechReferralSource.returning: 'Já era cliente',
    TechReferralSource.other: 'Outro',
    TechReferralSource.unknown: 'Não sabe / não indicou',
  };

  /// +351912345678 → 912 345 678. Other countries keep their code.
  static String phone(String e164) =>
      e164.replaceFirstMapped(RegExp(r'^\+351(\d{3})(\d{3})(\d{3})$'), (m) => '${m[1]} ${m[2]} ${m[3]}');
}
