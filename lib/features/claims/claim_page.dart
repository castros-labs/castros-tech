import 'dart:async';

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
import '../../app/widgets/missing_page.dart';
import '../../app/widgets/quote_views.dart';
import '../../app/widgets/section_title.dart';
import '../../domain/bridge/bridge_rules.dart';
import '../../domain/claims/claim_rules.dart';
import '../../domain/suppliers/supplier_rules.dart';
import '../../domain/workorders/work_order_rules.dart';
import 'claim_files_section.dart';
import 'claim_flow.dart';

/// A claim to a supplier, from the video to the money or the part (RF-TECH-79, 80, 83, 84).
class ClaimPage extends ConsumerStatefulWidget {
  const ClaimPage(this.id, {super.key});

  /// The one of its part.
  final String id;

  @override
  ConsumerState<ClaimPage> createState() => _ClaimPageState();
}

class _ClaimPageState extends ConsumerState<ClaimPage> {
  bool _isBusy = false;

  /// One change at a time: some of them ask the server.
  Future<void> _run(Future<void> Function() change) async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      await change();
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _delete(Doc<TechClaim> claim) => _run(() async {
    if (await deleteClaim(context, ref, claim) && mounted) context.pop();
  });

  @override
  Widget build(BuildContext context) {
    // Kept from here: a change needs them, and a correction what Finance did.
    if (ref.watch(claimsProvider).value?.find(widget.id)?.value.woId case final woId?) {
      ref
        ..listen(partsProvider(woId), (_, _) {})
        ..listen(stockProvider, (_, _) {})
        ..listen(suppliersProvider, (_, _) {});
    }
    return AsyncDocs(
      value: ref.watch(claimsProvider),
      builder: (context, claims) {
        final claim = claims.find(widget.id);
        if (claim == null || claim.value.deletedAt != null) {
          return const MissingPage('Esta reclamação já não existe.');
        }
        final woId = claim.value.woId;
        final order = ref.watch(workOrdersProvider).value?.find(woId);
        final events = ref.watch(bridgeEventsProvider(woId)).value;
        return Scaffold(
          appBar: AppBar(
            title: const Text('Reclamação'),
            actions: [
              if (claim.pending) const PendingIcon(),
              PopupMenuButton<void>(
                enabled: !_isBusy,
                tooltip: 'Opções da reclamação',
                itemBuilder: (_) => [
                  PopupMenuItem(
                    onTap: () => unawaited(_run(() => describeClaim(context, ref, claim))),
                    child: const Text('Corrigir descrição'),
                  ),
                  if (ClaimRules.previous(claim.value) != null)
                    PopupMenuItem(
                      onTap: () => unawaited(_run(() => goBack(context, ref, claim))),
                      child: const Text('Voltar um passo atrás'),
                    ),
                  if (ClaimRules.canDelete(claim.value))
                    PopupMenuItem(onTap: () => unawaited(_delete(claim)), child: const Text('Eliminar reclamação')),
                ],
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              if (_isBusy) const LinearProgressIndicator() else const SizedBox(height: 4),
              _Summary(claim.value, order),
              _NextStep(claim, run: _isBusy ? null : _run),
              _Rma(claim, run: _run),
              _Shipment(claim, events, run: _run),
              _Result(claim, events, run: _run),
              if (order != null) ClaimFilesSection(claim, order),
              _Cost(claim.value),
            ],
          ),
        );
      },
    );
  }
}

typedef _Run = Future<void> Function(Future<void> Function() change);

class _Summary extends StatelessWidget {
  const _Summary(this.claim, this.order);

  final TechClaim claim;
  final Doc<TechWorkOrder>? order;

  @override
  Widget build(BuildContext context) {
    final TechClaim(:partName, :supplierName, :warrantyUntil, :boughtOn, :openedOn, :description, :isException) = claim;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          title: Text(partName, style: Theme.of(context).textTheme.titleLarge),
          subtitle: Text(
            [
              '$supplierName · aberta a ${PtFormat.date(openedOn)}',
              if (boughtOn != null) 'Comprada a ${PtFormat.date(boughtOn)}',
              if (warrantyUntil == null)
                'Sem garantia registada'
              else
                '${isException ? 'Garantia terminou a' : 'Garantia até'} ${PtFormat.date(warrantyUntil)}',
            ].join('\n'),
          ),
        ),
        Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: SelectableText(description)),
        if (order case final order?)
          ListTile(
            leading: const Icon(Icons.build_outlined),
            title: Text(WorkOrderRules.number(order.value)),
            subtitle: Text(TechStrings.snapshotName(order.value.deviceSnapshot)),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Routes.workOrder(order.id)),
          ),
      ],
    );
  }
}

/// Where the claim is, and what the owner does next.
class _NextStep extends ConsumerWidget {
  const _NextStep(this.claim, {required this.run});

  final Doc<TechClaim> claim;
  final _Run? run;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final TechClaim(:status, :rmaNumber, :partRefund) = claim.value;
    VoidCallback? on(Future<void> Function() change) => run == null ? null : () => unawaited(run!(change));
    Widget main(String label, Future<void> Function() change) =>
        FilledButton(onPressed: on(change), child: Text(label));
    Widget other(String label, Future<void> Function() change) =>
        OutlinedButton(onPressed: on(change), child: Text(label));
    final asksShipping = ClaimRules.isShippingRefundAsked(claim.value) && claim.value.shippingRefund == null;
    final (String? text, List<Widget> buttons) = switch (status) {
      TechClaimStatus.exceptionRequested => (
        'À espera de saber se o fornecedor aceita a exceção.',
        [
          main('Aceite', () => decideException(context, ref, claim, isAccepted: true)),
          other('Recusada', () => decideException(context, ref, claim, isAccepted: false)),
        ],
      ),
      TechClaimStatus.rmaOpen => (
        rmaNumber == null
            ? 'Registe o RMA do fornecedor. Se ele já decidiu pelo vídeo, registe logo a resposta.'
            : 'Envie a peça ao fornecedor. Se ele já decidiu pelo vídeo, registe logo a resposta.',
        [
          if (rmaNumber == null)
            main('Registar RMA', () => editRma(context, ref, claim))
          else
            main('Peça enviada', () => shipClaim(context, ref, claim)),
          if (rmaNumber == null) other('Peça enviada', () => shipClaim(context, ref, claim)),
          other('Registar resposta', () => resolveClaim(context, ref, claim)),
        ],
      ),
      TechClaimStatus.shipped => (
        'À espera da resposta do fornecedor.',
        [main('Registar resposta', () => resolveClaim(context, ref, claim))],
      ),
      _ when ClaimRules.awaitsReplacement(claim.value) => (
        'À espera da peça de substituição.',
        [main('Peça chegou', () => receiveReplacement(context, ref, claim))],
      ),
      _ when partRefund?.state == TechRefundState.expected => (
        'À espera do reembolso da peça: ${PtFormat.money(partRefund!.amountCents)}.',
        [main('Recebido', () => receiveClaimRefund(context, ref, claim, ClaimMoney.rfd))],
      ),
      _ when claim.value.shippingRefund?.state == TechRefundState.expected => (
        'À espera do reembolso dos portes: ${PtFormat.money(claim.value.shippingRefund!.amountCents)}.',
        [main('Recebido', () => receiveClaimRefund(context, ref, claim, ClaimMoney.retrfd))],
      ),
      _ => (asksShipping ? null : 'Resolvida.', const <Widget>[]),
    };
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      color: scheme.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(TechStrings.claimStatuses[status]!, style: Theme.of(context).textTheme.titleMedium),
            ),
            if (text != null) ...[const SizedBox(height: 4), Text(text)],
            if (buttons.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(spacing: 12, runSpacing: 8, children: buttons),
            ],
            if (asksShipping) ...[
              const SizedBox(height: 12),
              const Text('O fornecedor reembolsa os portes?', style: TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  FilledButton.tonal(
                    onPressed: on(() => promiseShipping(context, ref, claim)),
                    child: const Text('Sim'),
                  ),
                  OutlinedButton(
                    onPressed: on(
                      () => setClaimRefund(
                        context,
                        ref,
                        claim,
                        ClaimMoney.retrfd,
                        const TechClaimRefund(state: TechRefundState.none, amountCents: Money.zero),
                      ),
                    ),
                    child: const Text('Não'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Rma extends ConsumerWidget {
  const _Rma(this.claim, {required this.run});

  final Doc<TechClaim> claim;
  final _Run run;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final TechClaim(:rmaNumber, :rmaOpenedOn, :instructions, :exceptionDecidedOn, :isException) = claim.value;
    if (rmaNumber == null && rmaOpenedOn == null && instructions == null && exceptionDecidedOn == null) {
      return const SizedBox.shrink();
    }
    final canEdit = claim.value.status != TechClaimStatus.exceptionRefused;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('RMA'),
        if (isException && exceptionDecidedOn != null)
          ListTile(
            leading: const Icon(Icons.gavel_outlined),
            title: Text(claim.value.status == TechClaimStatus.exceptionRefused ? 'Exceção recusada' : 'Exceção aceite'),
            subtitle: Text(PtFormat.date(exceptionDecidedOn)),
          ),
        if (rmaNumber != null || rmaOpenedOn != null || instructions != null)
          ListTile(
            leading: const Icon(Icons.confirmation_number_outlined),
            title: Text(rmaNumber ?? 'Sem número'),
            subtitle: Text(
              [if (rmaOpenedOn != null) 'Aberto a ${PtFormat.date(rmaOpenedOn)}', ?instructions].join('\n'),
            ),
            trailing: canEdit
                ? IconButton(
                    icon: const Icon(Icons.edit_outlined),
                    tooltip: 'Corrigir RMA',
                    onPressed: () => unawaited(run(() => editRma(context, ref, claim))),
                  )
                : null,
          )
        else if (canEdit && claim.value.status != TechClaimStatus.rmaOpen)
          _AddRma(onTap: () => unawaited(run(() => editRma(context, ref, claim)))),
      ],
    );
  }
}

class _AddRma extends StatelessWidget {
  const _AddRma({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) =>
      ListTile(leading: const Icon(Icons.add), title: const Text('Registar RMA'), onTap: onTap);
}

class _Shipment extends ConsumerWidget {
  const _Shipment(this.claim, this.events, {required this.run});

  final Doc<TechClaim> claim;
  final DocList<BridgeEvent>? events;
  final _Run run;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shipment = claim.value.shipment;
    if (shipment == null) return const SizedBox.shrink();
    final TechClaimShipment(:shippedOn, :carrier, :trackingNumber, :shippingCents) = shipment;
    final link = SupplierRules.link(trackingNumber);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Envio'),
        ListTile(
          leading: const Icon(Icons.local_shipping_outlined),
          title: Text(['Enviada a ${PtFormat.date(shippedOn)}', ?carrier].join(' · ')),
          subtitle: Text(
            [
              if (trackingNumber != null && link == null) 'Tracking $trackingNumber',
              if (shippingCents.isPositive)
                ['Portes ${PtFormat.money(shippingCents)}', ?_told(claim.value, events, ClaimMoney.ret)].join(' · ')
              else
                'Sem portes',
            ].join('\n'),
          ),
          trailing: IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: 'Corrigir envio',
            onPressed: () => unawaited(run(() => shipClaim(context, ref, claim))),
          ),
        ),
        if (trackingNumber != null)
          Padding(
            // Aligned with the text of the tile.
            padding: const EdgeInsetsDirectional.fromSTEB(56, 0, 16, 4),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: link != null
                  ? TextButton(onPressed: () => openOutside(context, link), child: const Text('Seguir envio'))
                  : TextButton(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: trackingNumber));
                        if (context.mounted) showMessage(context, 'Tracking copiado');
                      },
                      child: const Text('Copiar tracking'),
                    ),
            ),
          ),
        ClaimProofTile(claim),
      ],
    );
  }
}

/// "Finance: por confirmar". Null when it was not told.
String? _told(TechClaim claim, DocList<BridgeEvent>? events, ClaimMoney money) =>
    BridgeRules.claimMoney(claim, money) == null
    ? null
    : TechStrings.bridgeStatuses[events?.find(money.eventId(claim))?.value.status];

class _Result extends ConsumerWidget {
  const _Result(this.claim, this.events, {required this.run});

  final Doc<TechClaim> claim;
  final DocList<BridgeEvent>? events;
  final _Run run;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final TechClaim(:resolvedOn, :status, :replacement, :partRefund, :shippingRefund) = claim.value;
    if (resolvedOn == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Resposta do fornecedor'),
        ListTile(
          leading: Icon(ClaimRules.isConfirmed(claim.value) ? Icons.check_circle_outline : Icons.cancel_outlined),
          title: Text(TechStrings.claimStatuses[status]!),
          subtitle: Text(PtFormat.date(resolvedOn)),
        ),
        if (replacement != null)
          ListTile(
            leading: const Icon(Icons.inventory_2_outlined),
            title: Text(replacement.partId == null ? 'Peça guardada no stock' : 'Peça usada na reparação'),
            subtitle: Text('Chegou a ${PtFormat.date(replacement.receivedOn)}, sem custo'),
            trailing: PopupMenuButton<void>(
              tooltip: 'Opções da peça de substituição',
              itemBuilder: (_) => [
                PopupMenuItem(
                  onTap: () => unawaited(run(() => takeBackReplacement(context, ref, claim))),
                  child: const Text('Afinal não chegou'),
                ),
              ],
            ),
          ),
        if (partRefund != null) _RefundTile(claim, ClaimMoney.rfd, partRefund, events, run: run),
        if (shippingRefund != null) _RefundTile(claim, ClaimMoney.retrfd, shippingRefund, events, run: run),
      ],
    );
  }
}

class _RefundTile extends ConsumerWidget {
  const _RefundTile(this.claim, this.which, this.refund, this.events, {required this.run});

  final Doc<TechClaim> claim;
  final ClaimMoney which;
  final TechClaimRefund refund;
  final DocList<BridgeEvent>? events;
  final _Run run;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final TechClaimRefund(:state, :amountCents, :receivedOn) = refund;
    final isPart = which == ClaimMoney.rfd;
    void set(TechClaimRefund? refund) => unawaited(run(() => setClaimRefund(context, ref, claim, which, refund)));
    void receive() => unawaited(run(() => receiveClaimRefund(context, ref, claim, which)));
    final expected = TechClaimRefund(state: TechRefundState.expected, amountCents: amountCents);
    return ListTile(
      leading: const Icon(Icons.payments_outlined),
      title: Text(isPart ? 'Reembolso da peça' : 'Reembolso dos portes'),
      subtitle: Text(switch (state) {
        TechRefundState.expected => 'Por receber: ${PtFormat.money(amountCents)}',
        TechRefundState.received => [
          '${PtFormat.money(amountCents)}, recebido a ${PtFormat.date(receivedOn!)}',
          ?_told(claim.value, events, which),
        ].join('\n'),
        TechRefundState.none => 'Sem reembolso',
      }),
      trailing: PopupMenuButton<void>(
        tooltip: isPart ? 'Opções do reembolso da peça' : 'Opções do reembolso dos portes',
        itemBuilder: (_) => [
          if (state == TechRefundState.expected) ...[
            PopupMenuItem(onTap: receive, child: const Text('Recebido')),
            PopupMenuItem(
              onTap: () => set(TechClaimRefund(state: TechRefundState.none, amountCents: amountCents)),
              child: const Text('Não vai haver reembolso'),
            ),
          ],
          if (state == TechRefundState.received) ...[
            PopupMenuItem(onTap: receive, child: const Text('Corrigir reembolso')),
            PopupMenuItem(onTap: () => set(expected), child: const Text('Afinal não recebi')),
          ],
          if (state == TechRefundState.none)
            PopupMenuItem(
              // The shipping is asked again; the part goes back to what was promised.
              onTap: () => set(isPart ? expected : null),
              child: const Text('Afinal vai haver reembolso'),
            ),
        ],
      ),
    );
  }
}

/// Never shown to the client.
class _Cost extends StatelessWidget {
  const _Cost(this.claim);

  final TechClaim claim;

  @override
  Widget build(BuildContext context) {
    final cost = ClaimRules.cost(claim);
    if (ClaimRules.costs(claim).isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Só para si'),
        for (final (:on, :amount) in ClaimRules.costs(claim))
          AmountRow(
            '${amount.isNegative ? 'Reembolso' : 'Portes'} · ${PtFormat.date(on)}',
            amount.isNegative ? '+ ${PtFormat.money(-amount)}' : '− ${PtFormat.money(amount)}',
          ),
        AmountRow(
          cost.isNegative ? 'Recuperou' : 'Custo da reclamação',
          PtFormat.money(cost.isNegative ? -cost : cost),
          isStrong: true,
        ),
      ],
    );
  }
}
