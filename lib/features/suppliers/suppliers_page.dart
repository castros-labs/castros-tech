import 'dart:async';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/routes.dart';
import '../../app/strings.dart';
import '../../app/widgets/section_title.dart';

/// Where the parts come from, with the warranty each one gives (RF-TECH-81).
class SuppliersPage extends ConsumerWidget {
  const SuppliersPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('Fornecedores')),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: () => unawaited(context.push(Routes.newSupplier)),
      icon: const Icon(Icons.add),
      label: const Text('Novo fornecedor'),
    ),
    body: AsyncDocs(
      value: ref.watch(suppliersProvider),
      builder: (context, suppliers) {
        if (suppliers.docs.isEmpty && suppliers.invalid == 0) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Text(
                'Ainda não há fornecedores. A garantia de cada um passa para as peças que lhe comprar.',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }
        final archived = [...suppliers.docs.where((supplier) => !supplier.value.active)];
        return ListView(
          // The last one stays clear of the button.
          padding: const EdgeInsets.only(bottom: 88),
          children: [
            InvalidNotice(suppliers.invalid),
            for (final supplier in suppliers.docs)
              if (supplier.value.active) _SupplierTile(supplier),
            if (archived.isNotEmpty) const SectionTitle('Arquivados'),
            for (final supplier in archived) _SupplierTile(supplier),
          ],
        );
      },
    ),
  );
}

class _SupplierTile extends StatelessWidget {
  const _SupplierTile(this.supplier);

  final Doc<TechSupplier> supplier;

  @override
  Widget build(BuildContext context) {
    final TechSupplier(:name, :warranty, :returnShippingRefundCapCents) = supplier.value;
    return ListTile(
      leading: const Icon(Icons.local_shipping_outlined),
      title: Row(
        children: [
          Flexible(child: Text(name, overflow: TextOverflow.ellipsis)),
          if (supplier.pending) const PendingIcon(),
        ],
      ),
      subtitle: Text(
        [
          TechStrings.supplierWarranty(warranty),
          if (returnShippingRefundCapCents case final cap?) 'Reembolsa portes até ${PtFormat.money(cap)}',
        ].join('\n'),
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => unawaited(context.push(Routes.supplier(supplier.id))),
    );
  }
}
