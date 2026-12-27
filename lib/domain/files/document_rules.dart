import 'dart:convert';
import 'dart:math';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:crypto/crypto.dart';

import '../payments/payment_rules.dart';
import '../workorders/work_order_rules.dart';
import 'photo_rules.dart';

/// Why there is no "Resumo de Reparação" yet.
enum DocumentIssue { notReady, cancelled, needsPrice, needsResolution }

/// The stored versions of one PDF. [isStale] when the work order says something else now.
typedef DocumentVersions = ({String? id, TechDocument? latest, bool isStale, int next});

/// The PDFs for the client (docs/04-domain/documents-pdf.md, `tech-documents.json`). They only know
/// client prices: the model has no place for a cost, a margin or the unlock code.
abstract final class DocumentRules {
  static const defaultConditions = [
    'O cliente é responsável pela cópia de segurança dos seus dados antes da entrega do equipamento.',
    'O diagnóstico pode implicar a abertura do equipamento. Danos pré-existentes ficam registados neste comprovativo.',
    'O orçamento é comunicado antes de qualquer reparação com custo e só avança com a aprovação do cliente.',
    'Equipamentos não levantados no prazo de 90 dias após o aviso de "pronto" podem ser considerados abandonados.',
    'Atividade de hobby sem fins comerciais. Este documento não tem valor fiscal.',
    'Privacidade: o nome e o contacto são usados apenas para esta reparação e o contacto relacionado. São anonimizados '
        'ao fim de 5 anos sem atividade.',
  ];

  static DocumentIssue? issue(TechDocumentKind kind, TechWorkOrder order) {
    if (kind == TechDocumentKind.intakeReceipt) return null;
    return switch (order.status) {
      TechWorkOrderStatus.closed => DocumentIssue.cancelled,
      TechWorkOrderStatus.ready || TechWorkOrderStatus.delivered || TechWorkOrderStatus.inWarranty =>
        order.finalPriceCents == null
            ? DocumentIssue.needsPrice
            : (order.resolution ?? '').isEmpty
            ? DocumentIssue.needsResolution
            : null,
      _ => DocumentIssue.notReady,
    };
  }

  /// [code] only says whether one was given in this repair.
  static WoDocument build(
    TechDocumentKind kind,
    String orderId,
    TechWorkOrder order, {
    required TechUnlockCode? code,
    required TechDocumentSettings? settings,
    required DateTime issuedAt,
  }) {
    final TechWorkOrder(clientSnapshot: client, deviceSnapshot: device) = order;
    final isReceipt = kind == TechDocumentKind.intakeReceipt;
    return WoDocument(
      kind: isReceipt ? WoDocumentKind.intakeReceipt : WoDocumentKind.serviceSummary,
      issuedAt: issuedAt,
      number: WorkOrderRules.number(order),
      issuer: WoDocumentIssuer(
        brandName: "castro's",
        logoAsset: 'logo-v1',
        phone: settings?.phoneE164,
        website: settings?.website,
      ),
      client: WoDocumentClient(name: client.name, phone: client.phoneE164),
      device: WoDocumentDevice(
        category: device.category,
        brand: device.brand,
        model: device.model,
        serialOrImei: device.serialOrImei,
      ),
      intake: isReceipt
          ? WoDocumentIntake(
              receivedOn: order.receivedOn,
              reportedProblem: order.reportedProblem,
              visibleDamage: order.visibleDamage,
              conditions: settings?.conditions ?? defaultConditions,
              unlockCodeProvided: _isCodeProvided(orderId, order, code),
            )
          : null,
      service: isReceipt
          ? null
          : WoDocumentService(
              diagnosis: order.diagnosis,
              resolution: order.resolution!,
              deliveredOn: order.deliveredOn,
            ),
      costs: isReceipt ? null : _costs(order),
      repairWarranty: switch (order.repairWarranty) {
        TechRepairWarranty(enabled: true, :final days, :final until?) when !isReceipt => WoDocumentRepairWarranty(
          days: days,
          until: until,
        ),
        _ => null,
      },
      footerNotice: isReceipt
          ? 'Documento informativo sem valor fiscal.'
          : 'Documento informativo sem valor fiscal — não serve de fatura',
    );
  }

  /// Changed on the page of the device, it does not say in which work order.
  static bool _isCodeProvided(String orderId, TechWorkOrder order, TechUnlockCode? code) => switch (code) {
    null => false,
    TechUnlockCode(:final updatedInWo?) => updatedInWo == orderId,
    TechUnlockCode(:final updatedAt) => !WorkOrderRules.dayOf(updatedAt).isBefore(order.receivedOn),
  };

  /// What the client accepted. The labour is what is left of the price, so that it always adds up.
  static WoDocumentCosts _costs(TechWorkOrder order) {
    final quote = order.quote;
    final lines = quote?.approvedOn == null ? const <TechQuoteLine>[] : quote!.lines;
    final parts = [
      for (final TechQuoteLine(:description, :quantity, :clientUnitCents, :isGift) in lines)
        WoDocumentPart(
          description: description,
          quantity: quantity,
          unitPriceCents: clientUnitCents,
          totalCents: clientUnitCents * quantity,
          isGift: isGift ? true : null,
        ),
    ];
    final shipping = order.shippingClientCents ?? Money.zero;
    final total = order.finalPriceCents!;
    final subtotal = Money.sum(parts.map((part) => part.totalCents)) + shipping;
    final paid = PaymentRules.summary(order).paid;
    return WoDocumentCosts(
      parts: parts,
      shippingCents: shipping,
      laborCents: total - subtotal,
      subtotalCents: subtotal,
      totalCents: total,
      paidCents: Money(max(paid.cents, 0)),
      dueCents: Money(max((total - paid).cents, 0)),
    );
  }

  /// What [document] says about the repair. What the owner sets for all of them, and whether a code was
  /// given, do not make the old ones out of date.
  static String hash(WoDocument document) {
    final said = document.toJson()
      ..remove('issuedAt')
      ..remove('issuer');
    if (said['intake'] case final Map<String, Object?> intake) {
      said['intake'] = {...intake}
        ..remove('conditions')
        ..remove('unlockCodeProvided');
    }
    return sha256.convert(utf8.encode(canonicalJson(said))).toString();
  }

  /// [now] is the [hash] of the one that would be made at this moment. Null when none can.
  static DocumentVersions versions(
    Iterable<({String id, TechDocument document})> stored,
    TechDocumentKind kind,
    String? now,
  ) {
    ({String id, TechDocument document})? latest;
    for (final entry in stored) {
      if (entry.document.kind != kind) continue;
      final other = latest?.document;
      final order = other == null
          ? 1
          : entry.document.version != other.version
          ? entry.document.version - other.version
          : entry.document.generatedAt.compareTo(other.generatedAt);
      if (order > 0) latest = entry;
    }
    final document = latest?.document;
    return (
      id: latest?.id,
      latest: document,
      isStale: document != null && now != null && document.inputHash != now,
      next: (document?.version ?? 0) + 1,
    );
  }

  static FilePlace place(String number, TechDocumentKind kind, int version) => (
    folder: PhotoRules.folder(number),
    name: '${number}_${kind == TechDocumentKind.intakeReceipt ? 'rececao' : 'resumo'}_v$version.pdf',
  );
}
