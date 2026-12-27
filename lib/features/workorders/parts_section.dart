import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/routes.dart';
import '../../app/strings.dart';
import '../../app/widgets/contact_buttons.dart';
import '../../app/widgets/section_title.dart';
import '../../domain/bridge/bridge_rules.dart';
import '../../domain/claims/claim_rules.dart';
import '../../domain/files/invoice_rules.dart';
import '../../domain/parts/part_rules.dart';
import '../../domain/suppliers/supplier_rules.dart';
import '../../domain/workorders/work_order_rules.dart';
import 'closure_flow.dart';
import 'part_flow.dart';

/// The parts of a work order, from the purchase to the installation (RF-TECH-16, 18, 82, 85).
class PartsSection extends ConsumerWidget {
  const PartsSection(this.order, {super.key});

  final Doc<TechWorkOrder> order;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final parts = [...PartRules.current(ref.watch(partsProvider(order.id)).value?.docs ?? const [])];
    final canAdd = PartRules.canAddExtra(order.value);
    if (parts.isEmpty && !canAdd) return const SizedBox.shrink();
    final toBuy = partsToBuy(parts);
    final claims = ref.watch(claimsProvider).value;
    final claimed = ClaimRules.claimedOf(claims?.docs ?? const [], order.id);
    // Listened to from here, so that a correction already knows what Finance did.
    final events = parts.any((part) => part.value.bridgeEventId != null)
        ? ref.watch(bridgeEventsProvider(order.id)).value
        : null;
    final invoices = parts.any((part) => PartRules.isBought(part.value))
        ? ref.watch(invoicesOfProvider((of: InvoiceOf.order, id: order.id))).value
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Peças'),
        for (final part in parts)
          // One element of the screen reader each, with its own place.
          Semantics(
            container: true,
            child: _PartTile(
              order,
              part,
              events?.find(part.value.bridgeEventId)?.value,
              invoices: InvoiceRules.of(invoices, part.id),
              claim: claimed.contains(part.id) ? claims?.find(part.id)?.value : null,
              isReplacement: ClaimRules.isReplacement(part.id, claimed),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              if (toBuy.isNotEmpty && canAdd && order.value.status != TechWorkOrderStatus.awaitingParts)
                FilledButton.tonalIcon(
                  onPressed: () => buyParts(context, ref, order.id, toBuy),
                  icon: const Icon(Icons.shopping_cart_outlined),
                  label: const Text('Encomendar peças'),
                ),
              if (canAdd)
                OutlinedButton.icon(
                  onPressed: () => addExtraPart(context, ref, order),
                  icon: const Icon(Icons.add),
                  label: const Text('Adicionar peça'),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PartTile extends ConsumerWidget {
  const _PartTile(
    this.order,
    this.part,
    this.event, {
    required this.invoices,
    required this.claim,
    required this.isReplacement,
  });

  final Doc<TechWorkOrder> order;
  final Doc<TechPart> part;
  final BridgeEvent? event;

  /// How many it has.
  final int invoices;

  /// To its supplier.
  final TechClaim? claim;

  /// It came from a claim, at no cost.
  final bool isReplacement;

  static const _icons = {
    TechPartState.planned: Icons.shopping_cart_outlined,
    TechPartState.ordered: Icons.local_shipping_outlined,
    TechPartState.received: Icons.inventory_2_outlined,
    TechPartState.installed: Icons.build_circle_outlined,
    TechPartState.keptInInventory: Icons.inventory_2_outlined,
    TechPartState.returnedToSupplier: Icons.assignment_return_outlined,
    TechPartState.backToStock: Icons.inventory_2_outlined,
  };

  String get _state {
    final TechPart(:state, :orderedOn, :receivedOn, :installedOn, :supplierName) = part.value;
    return [
      switch (state) {
        TechPartState.planned when order.value.status == WoStatus.closed => 'Não chegou a ser comprada',
        TechPartState.planned => 'Pendente de compra',
        TechPartState.ordered => 'Encomendada a ${PtFormat.date(orderedOn!)}',
        TechPartState.received when PartRules.isFromStock(part.value) => 'Do stock, a ${PtFormat.date(receivedOn!)}',
        TechPartState.received => 'Rececionada a ${PtFormat.date(receivedOn!)}',
        TechPartState.installed => 'Instalada a ${PtFormat.date(installedOn!)}',
        TechPartState.keptInInventory => 'Guardada em inventário',
        TechPartState.returnedToSupplier when claim != null => 'Em reclamação ao fornecedor',
        TechPartState.returnedToSupplier => 'Devolvida ao fornecedor',
        TechPartState.backToStock => 'Voltou ao stock',
      },
      ?supplierName,
    ].join(' · ');
  }

  /// Its cost is already the loss of a cancelled work order (RF-TECH-71).
  String _expensed(WidgetRef ref) {
    final TechPart(:quantity, :expensedUnits, :expensedWoIds) = part.value;
    final orders = ref.watch(workOrdersProvider).value;
    final numbers = [
      for (final id in expensedWoIds ?? const <String>[])
        if (orders?.find(id)?.value case final order?) WorkOrderRules.number(order),
    ];
    return [
      expensedUnits == quantity ? 'Custo já contabilizado' : 'Custo de $expensedUnits já contabilizado',
      // The stock does not tell which of them the unit came from.
      switch (numbers) {
        [] => 'noutra reparação',
        [final only] => 'na $only',
        [...final others, final last] => 'na ${others.join(', ')} ou $last',
      },
    ].join(' ');
  }

  /// "Prevista para 05/12/2026". A late one is bold, not only coloured.
  TextSpan? _arrival(BuildContext context, WidgetRef ref) {
    final open = order.value.openOrders?[part.id];
    if (part.value.state != TechPartState.ordered || open == null) return null;
    final isLate = !today().isBefore(PartRules.lateFrom(open, ref.watch(alertDaysProvider).partLateDays));
    final expectedOn = open.expectedOn;
    if (expectedOn == null && !isLate) return null;
    final when = expectedOn == null
        ? 'encomendada ${TechStrings.daysAgo(open.orderedOn.daysUntil(today()))}'
        : 'prevista para ${PtFormat.date(expectedOn)}';
    return TextSpan(
      text: isLate ? '\nAtrasada: $when' : '\nP${when.substring(1)}',
      style: isLate ? TextStyle(color: Theme.of(context).colorScheme.error, fontWeight: FontWeight.w600) : null,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final TechPart(:state, :orderRef, :trackingNumber, :warranty, :warrantyUntil) = part.value;
    final isHere = PartRules.isHere(part.value);
    final tracking = state == TechPartState.ordered ? trackingNumber : null;
    final link = SupplierRules.link(tracking);
    final notes = [
      if (state == TechPartState.ordered && orderRef != null) 'Encomenda $orderRef',
      if (tracking != null && link == null) 'Tracking $tracking',
      if (isHere && PartRules.isBought(part.value))
        if (warrantyUntil != null)
          today().isAfter(warrantyUntil)
              ? 'Garantia do fornecedor terminou a ${PtFormat.date(warrantyUntil)}'
              : 'Garantia do fornecedor até ${PtFormat.date(warrantyUntil)}'
        else if (warranty == null)
          'Sem garantia do fornecedor',
      if (claim case final claim?) 'Reclamação · ${TechStrings.claimStatuses[claim.status]}',
      if (isReplacement) 'Peça de substituição do fornecedor, sem custo',
      if (part.value.keepOnArrival ?? false) 'Entra no stock quando chegar',
      if (state == TechPartState.installed && PartRules.isFromStock(part.value)) 'Do stock',
      if (PartRules.isHere(part.value) && part.value.expensedUnits != null) _expensed(ref),
      if (PartRules.isDropped(part.value)) 'Ficou fora do orçamento: não é cobrada',
      if (part.value.isWarrantyWork ?? false)
        'Usada em garantia: não é cobrada'
      else if (PartRules.isExtra(part.value))
        'Fora do orçamento: não é cobrada',
      if (PartRules.isBought(part.value) && invoices > 0) 'Com ${TechStrings.invoices(invoices)}',
      if (BridgeRules.isTold(part.value)) ?TechStrings.bridgeStatuses[event?.status],
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          leading: Icon(_icons[state]),
          title: Text(TechStrings.partName(part.value)),
          subtitle: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: _state),
                ?_arrival(context, ref),
                for (final note in notes) TextSpan(text: '\n$note'),
              ],
            ),
          ),
          trailing: _menu(context, ref),
        ),
        if (state == TechPartState.ordered)
          Padding(
            // Aligned with the text of the tile.
            padding: const EdgeInsetsDirectional.fromSTEB(56, 0, 16, 8),
            child: Wrap(
              spacing: 8,
              children: [
                FilledButton.tonal(
                  onPressed: () => receivePart(context, ref, order.id, part),
                  child: const Text('Chegou'),
                ),
                if (link != null)
                  TextButton(onPressed: () => openOutside(context, link), child: const Text('Seguir encomenda'))
                else if (tracking != null)
                  TextButton(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: tracking));
                      if (context.mounted) showMessage(context, 'Tracking copiado');
                    },
                    child: const Text('Copiar tracking'),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  PopupMenuItem<void> _invoicesItem(BuildContext context, WidgetRef ref) => PopupMenuItem(
    onTap: () => openPartInvoices(context, ref, order, part),
    child: Text(invoices == 0 ? 'Juntar fatura' : 'Faturas'),
  );

  PopupMenuItem<void>? _claimItem(BuildContext context) => claim != null
      ? PopupMenuItem(onTap: () => context.push(Routes.claim(part.id)), child: const Text('Ver reclamação'))
      : ClaimRules.canClaim(part.value)
      ? PopupMenuItem(
          onTap: () => context.push(Routes.newClaim(order.id, part.id)),
          child: const Text('Reclamar ao fornecedor'),
        )
      : null;

  Widget? _menu(BuildContext context, WidgetRef ref) {
    final claimItem = _claimItem(context);
    final state = part.value.state;
    final isHere = PartRules.isHere(part.value);
    final isClosed = order.value.status == WoStatus.closed;
    final isWaiting = part.value.keepOnArrival ?? false;
    if (isClosed && (state == TechPartState.keptInInventory || isWaiting)) {
      return PopupMenuButton<void>(
        tooltip: 'Opções da peça',
        itemBuilder: (_) => [
          if (PartRules.isBought(part.value)) _invoicesItem(context, ref),
          PopupMenuItem(
            onTap: () => undecidePart(context, ref, order.id, part.id),
            child: const Text('Voltar a decidir'),
          ),
        ],
      );
    }
    final isBought = PartRules.isBought(part.value);
    // Sent back, kept or in the stock again: the purchase is what it was.
    if (!isHere && state != TechPartState.planned && state != TechPartState.ordered) {
      return isBought || claimItem != null
          ? PopupMenuButton<void>(
              tooltip: 'Opções da peça',
              itemBuilder: (_) => [if (isBought) _invoicesItem(context, ref), ?claimItem],
            )
          : null;
    }
    final isFromStock = PartRules.isFromStock(part.value);
    // Its claim counts on how it was bought.
    final isFree = claim == null && !isReplacement;
    final canBuy = isFree && !isBought && !isFromStock && (isHere || PartRules.canAddExtra(order.value));
    final canUseStock = state == TechPartState.planned && PartRules.canAddExtra(order.value);
    final canReturn = isFree && PartRules.canReturnToStock(order.value, part.value);
    final canRemove = isFree && PartRules.canRemove(part.value);
    if (!isBought && !canBuy && !canReturn && !canRemove && claimItem == null) return null;
    return PopupMenuButton<void>(
      tooltip: 'Opções da peça',
      itemBuilder: (_) => [
        if (canBuy)
          PopupMenuItem(
            onTap: () => buyParts(context, ref, order.id, [part]),
            child: Text(isHere ? 'Registar compra' : 'Encomendar'),
          ),
        if (canUseStock)
          PopupMenuItem(onTap: () => useStock(context, ref, order.id, part), child: const Text('Usar do stock')),
        if (canReturn)
          PopupMenuItem(
            onTap: () => returnToStock(context, ref, order.id, part.id),
            child: const Text('Devolver ao stock'),
          ),
        if (isBought) ...[
          _invoicesItem(context, ref),
          PopupMenuItem(
            onTap: () => correctPurchase(context, ref, order.id, part),
            child: const Text('Corrigir compra'),
          ),
          if (isFree)
            PopupMenuItem(
              onTap: () => cancelPurchase(context, ref, order.id, part),
              child: Text(isHere ? 'Anular compra' : 'Anular encomenda'),
            ),
        ],
        if (isFree && state == TechPartState.received && !isFromStock)
          PopupMenuItem(
            onTap: () => putPartBack(context, ref, order.id, part.id),
            child: const Text('Afinal não chegou'),
          ),
        if (isHere && !isClosed)
          PopupMenuItem(
            onTap: () =>
                setPartInstalled(context, ref, order.id, part.id, isInstalled: state != TechPartState.installed),
            child: Text(state == TechPartState.installed ? 'Não foi instalada' : 'Foi instalada'),
          ),
        ?claimItem,
        if (canRemove)
          PopupMenuItem(
            onTap: () => removePart(context, ref, order.id, part.id),
            child: const Text('Tirar da reparação'),
          ),
      ],
    );
  }
}
