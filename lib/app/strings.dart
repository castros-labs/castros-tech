import 'package:castros_contracts/castros_contracts.dart';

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
    Refusal.needsConnection => 'Sem ligação. Ligue-se à internet para eliminar.',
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
