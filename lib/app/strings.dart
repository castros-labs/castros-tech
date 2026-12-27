import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';

import '../domain/alerts/alert_rules.dart';
import '../domain/claims/claim_rules.dart';
import '../domain/files/document_rules.dart';
import '../domain/files/invoice_rules.dart';
import '../domain/files/photo_rules.dart';
import '../domain/payments/payment_rules.dart';
import '../domain/profit/period.dart';
import '../domain/refusal.dart';
import '../domain/workorders/bench_filter.dart';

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
    Refusal.serverRefused => 'O servidor não aceitou a alteração. Nada foi gravado.',
    Refusal.statusChange => 'Esta mudança de estado já não é possível.',
    Refusal.workOrderChanged => 'A reparação foi alterada entretanto.',
    Refusal.stockChanged => 'O stock foi alterado entretanto. Veja e tente outra vez.',
    Refusal.workOrderInProgress => 'Esta reparação já avançou e não pode ser eliminada. Conclua-a como cancelada.',
    Refusal.numberingStarted => 'A numeração já começou e não pode ser alterada.',
    Refusal.refundTooHigh => 'O cliente ficaria com mais dinheiro devolvido do que pagou.',
    Refusal.hasPurchases => 'Esta reparação tem peças compradas. Anule primeiro as compras.',
    Refusal.orderedQuantity =>
      'Uma peça deste orçamento já foi comprada noutra quantidade. Para comprar mais, junte outra linha.',
    Refusal.supplierExists => 'Já existe um fornecedor com esse nome.',
    Refusal.stockUsed => 'Esta peça já saiu do stock para outra reparação.',
    Refusal.hasStockParts => 'Esta reparação tem peças do stock. Devolva-as primeiro ao stock.',
    Refusal.fileUnreadable => 'Não foi possível abrir o ficheiro. Escolha um PDF ou uma imagem.',
    Refusal.fileTooBig => 'O ficheiro tem mais de 5 MB.',
    Refusal.partHasClaim =>
      'Esta peça tem uma reclamação ao fornecedor. Elimine primeiro a reclamação, em Mais → Reclamações.',
    Refusal.claimChanged => 'A reclamação foi alterada entretanto. Veja e tente outra vez.',
    Refusal.videoUnreadable => 'Não foi possível usar este vídeo. Grave-o com a câmara do telemóvel ou escolha outro.',
    Refusal.videoTooBig => 'O vídeo tem mais de ${ClaimRules.maxVideoMegabytes} MB. Grave um mais curto.',
    Refusal.expenseChanged => 'O gasto foi alterado entretanto. Veja e tente outra vez.',
    Refusal.hasPayments => 'Esta reparação tem dinheiro registado. Anule primeiro os movimentos.',
  };

  /// The rules refused it whole: the event had been confirmed while this phone was offline.
  static const eventRefused =
      'O movimento não foi alterado: a Finance já o tinha tratado. Abra-o e corrija-o outra vez.';

  /// The rules refused it whole: another phone had already made this movement.
  static const stockRefused =
      'A alteração não foi gravada: o stock mudou entretanto. Abra a reparação e tente outra vez.';

  /// The same for a replacement that goes to the stock.
  static const claimStockRefused =
      'A peça de substituição não foi gravada: o stock mudou entretanto. Abra a reclamação e tente outra vez.';

  static const claims = 'Reclamações';
  static const claimStatuses = {
    TechClaimStatus.exceptionRequested: 'Exceção pedida',
    TechClaimStatus.exceptionRefused: 'Exceção recusada',
    TechClaimStatus.rmaOpen: 'RMA aberto',
    TechClaimStatus.shipped: 'Peça enviada',
    TechClaimStatus.confirmedReplacement: 'Avaria confirmada: substituição',
    TechClaimStatus.confirmedRefund: 'Avaria confirmada: reembolso',
    TechClaimStatus.rejected: 'Avaria não confirmada',
  };

  /// What the owner should know before asking the supplier. Null inside the warranty.
  static String? claimWarning(ClaimStart start) => switch (start.cover) {
    ClaimCover.inWarranty => null,
    ClaimCover.exceptionWindow => _expired(start),
    ClaimCover.expired => '${_expired(start)}: recusa provável',
    ClaimCover.noWarranty || ClaimCover.notReceived => 'Sem garantia registada',
  };

  static String _expired(ClaimStart start) {
    final days = start.daysExpired!;
    return 'Garantia expirada há ${days == 1 ? '1 dia' : '$days dias'}';
  }

  static const videosFull = 'Cada reparação leva até ${ClaimRules.maxVideos} vídeos.';
  static const videoNotStored = 'Não foi possível guardar o vídeo neste telemóvel.';

  static const overheads = 'Consumíveis e ferramentas';
  static const overheadKinds = {TechOverheadKind.consumable: 'Consumível', TechOverheadKind.tool: 'Ferramenta'};
  static const goneReasons = {
    TechToolGoneReason.broken: 'Avariada',
    TechToolGoneReason.sold: 'Vendida',
    TechToolGoneReason.lost: 'Perdida',
  };

  /// "Março de 2026", or "2026".
  static String period(Period period) {
    final month = period.month;
    if (month == null) return '${period.year}';
    final text = PtFormat.month(YearMonth(period.year, month));
    return '${text[0].toUpperCase()}${text.substring(1)}';
  }

  /// "1 unidade", "12 unidades".
  static String units(int quantity) =>
      '${quantity < 0 ? '−' : ''}${quantity.abs()} ${quantity.abs() == 1 ? 'unidade' : 'unidades'}';

  /// "Ecrã · Marca A X10".
  static String stockItem(TechStockItem item) => [item.description, ?item.model].join(' · ');

  /// "62,16 + 6,17 + 4,50 − 62,16 = 10,67 €": parts, shipping, sending back, refunds. Only for the owner.
  static String lossBreakdown(WorkOrderCost cost) {
    String amount(Money money) =>
        money.isZero ? '0' : PtFormat.money(money).replaceAll('\u00A0€', '').replaceAll(' €', '');
    return '${amount(cost.parts)} + ${amount(cost.shipping)} + ${amount(cost.returnShipping)} '
        '− ${amount(cost.refunds)} = ${PtFormat.money(cost.total)}';
  }

  static const paymentKinds = {
    TechPaymentKind.deposit: 'Sinal',
    TechPaymentKind.payment: 'Pagamento',
    TechPaymentKind.refund: 'Reembolso',
  };

  static const paymentMethods = {
    TechPaymentMethod.cash: 'Numerário',
    TechPaymentMethod.mbway: 'MB Way',
    TechPaymentMethod.transfer: 'Transferência',
  };

  static const paymentStatuses = {
    TechPaymentStatus.unpaid: 'Por pagar',
    TechPaymentStatus.partial: 'Pago em parte',
    TechPaymentStatus.paid: 'Pago',
    TechPaymentStatus.settled: 'Sem valor a cobrar',
    TechPaymentStatus.depositToRefund: 'Sinal por devolver',
  };

  static const Map<BridgeEventStatus?, String> bridgeStatuses = {
    BridgeEventStatus.pending: 'Finance: por confirmar',
    BridgeEventStatus.confirmed: 'Finance: confirmado',
    BridgeEventStatus.dismissed: 'Finance: ignorado',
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

  static const benchFilters = {
    BenchFilter.ready: 'Prontas por levantar',
    BenchFilter.unpaid: 'Entregues por pagar',
    BenchFilter.depositToRefund: 'Sinais por devolver',
    BenchFilter.late: 'Encomendas atrasadas',
    BenchFilter.arriving: 'Peças previstas para hoje',
    BenchFilter.stalled: 'Paradas',
    BenchFilter.undecided: 'Peças por decidir',
    BenchFilter.receivable: 'Por receber',
    BenchFilter.refunds: 'Reembolsos por receber',
  };

  /// Text of a notification. Only the number: a client can see the phone.
  static String alert(AlertKind kind, String number, int daysInState) => switch (kind) {
    AlertKind.partOrderLate => '$number com encomenda atrasada',
    AlertKind.woStalled => '$number parada ${daysAgo(daysInState)}',
    AlertKind.woReadyNotPicked => '$number pronta ${daysAgo(daysInState)}',
    AlertKind.woDeliveredUnpaid => '$number entregue e por pagar',
    AlertKind.woClosedDepositToRefund => '$number com sinal por devolver',
    AlertKind.claimStalled => '$number com reclamação parada ${daysAgo(daysInState)}',
  };

  static const customizeHome = 'Personalizar Hoje';
  static const referrals = 'Recomendações';
  static const deletedClient = 'Cliente eliminado';

  static String possibleWarranty(TechWorkOrder order) =>
      'Possível garantia: ${order.woNumber ?? order.provisionalNumber}';

  /// Message to a client whose device can be picked up. The owner sends it.
  static String readyMessage(TechWorkOrder order) {
    // Back from a warranty return, that price was already of the first delivery.
    final price = order.deliveredOn == null ? order.finalPriceCents : null;
    final (status: _, :paid, deposit: _, :due) = PaymentRules.summary(order);
    return [
      'Olá ${order.clientSnapshot.name}! O ${snapshotName(order.deviceSnapshot)} já está pronto',
      '(${order.woNumber ?? order.provisionalNumber}).',
      if (price != null && due != null)
        !paid.isPositive
            ? 'Valor: ${PtFormat.money(price)}.'
            : due.isPositive
            ? 'Falta pagar: ${PtFormat.money(due)}.'
            : 'Já está pago.',
      'Quando der jeito, combinamos a entrega.',
    ].join(' ');
  }

  /// Only what is missing: nothing else of the accounts goes in it.
  static String reminderMessage(TechWorkOrder order, Money due) =>
      'Olá ${order.clientSnapshot.name}, fica a faltar ${PtFormat.money(due)} da reparação '
      '${order.woNumber ?? order.provisionalNumber}. Obrigado!';

  /// "70 €". Client prices have no cents.
  static String euros(Money amount) =>
      amount.cents % 100 == 0 && amount.cents.abs() < 100000 ? '${amount.cents ~/ 100}\u00A0€' : PtFormat.money(amount);

  /// Message with the quote. It is built from [TechQuote], which has no cost, margin or shop.
  static String quoteMessage(TechWorkOrder order, TechQuote quote) {
    final lines = [
      for (final line in quote.lines)
        [
          if (line.quantity > 1) '${line.quantity} ×',
          line.description,
          line.isGift ? 'oferta' : euros(line.clientUnitCents * line.quantity),
        ].join(' '),
      if (quote.shippingCents.isPositive) 'portes ${euros(quote.shippingCents)}',
      if (quote.laborCents.isPositive) 'mão de obra ${euros(quote.laborCents)}',
      if (quote.laborCents.isNegative) 'desconto ${euros(quote.laborCents.abs())}',
    ];
    return [
      'Olá ${order.clientSnapshot.name}! O orçamento para o ${snapshotName(order.deviceSnapshot)}',
      'é de ${euros(quote.totalCents)}${lines.isEmpty ? '' : ' (${lines.join(', ')})'}.',
      'O orçamento é gratuito. Avanço com a reparação?',
    ].join(' ');
  }

  static const quoteChannels = {
    TechQuoteChannel.whatsapp: 'WhatsApp',
    TechQuoteChannel.call: 'Chamada',
    TechQuoteChannel.inPerson: 'Presencial',
  };

  static const partTypes = {
    TechPartType.display: 'Ecrã',
    TechPartType.battery: 'Bateria',
    TechPartType.chargePort: 'Conector de carga',
    TechPartType.backCover: 'Tampa traseira',
    TechPartType.camera: 'Câmara',
    TechPartType.speaker: 'Altifalante / auricular',
    TechPartType.keyboard: 'Teclado',
    TechPartType.fan: 'Ventoinha',
    TechPartType.accessory: 'Acessório',
    TechPartType.other: 'Outro',
  };

  /// "2 × Ecrã".
  static String partName(TechPart part) =>
      part.quantity == 1 ? part.description : '${part.quantity} × ${part.description}';

  /// "Garantia de 12 meses".
  static String supplierWarranty(TechSupplierWarranty? warranty) => switch (warranty) {
    null => 'Sem garantia',
    TechSupplierWarranty(unit: TechWarrantyUnit.months, :final value) =>
      'Garantia de ${value == 1 ? '1 mês' : '$value meses'}',
    TechSupplierWarranty(:final value) => 'Garantia de ${value == 1 ? '1 dia' : '$value dias'}',
  };

  static const totalNotMultipleOf5 = 'O total tem de ser múltiplo de 5 €';

  /// 8761 → "87,6%".
  static String percent(int basisPoints) {
    final tenths = Money(basisPoints).ratio(1, 10).cents;
    return '${tenths ~/ 10}${tenths % 10 == 0 ? '' : ',${tenths % 10}'}%';
  }

  static const codeTypes = {
    TechUnlockCodeType.pin: 'PIN',
    TechUnlockCodeType.password: 'Palavra-passe',
    TechUnlockCodeType.pattern: 'Padrão',
  };

  /// Those that can be chosen.
  static const photoKinds = {
    TechPhotoKind.intake: 'Entrada/Danos',
    TechPhotoKind.during: 'Durante',
    TechPhotoKind.output: 'Saída',
  };

  /// Old photos can still be of an invoice, which now belongs to its purchase.
  static String photoKind(TechPhotoKind kind) => photoKinds[kind] ?? 'Fatura do fornecedor';
  static const photosFull = 'Cada reparação leva até ${PhotoRules.max} fotografias.';

  static String invoices(int count) => count == 1 ? '1 fatura' : '$count faturas';
  static const invoicesFull = 'Cada compra leva até ${InvoiceRules.max} faturas.';
  static const invoiceNotStored = 'Não foi possível guardar a fatura neste telemóvel.';

  static const documents = {
    TechDocumentKind.intakeReceipt: 'Comprovativo de Receção',
    TechDocumentKind.serviceSummary: 'Resumo de Reparação',
  };
  static String documentIssue(DocumentIssue issue) => switch (issue) {
    DocumentIssue.notReady => 'Disponível quando a reparação estiver Pronta.',
    DocumentIssue.cancelled => 'A reparação foi cancelada.',
    DocumentIssue.needsPrice => 'Falta o valor final.',
    DocumentIssue.needsResolution => 'Falta escrever a resolução.',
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
