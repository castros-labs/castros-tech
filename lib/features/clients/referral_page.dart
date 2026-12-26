import 'dart:async';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/strings.dart';
import '../../app/widgets/feedback.dart';
import '../../app/widgets/missing_page.dart';
import '../../app/widgets/referral_fields.dart';

/// The client remembered later who recommended the owner (RF-TECH-88).
class ReferralPage extends ConsumerStatefulWidget {
  const ReferralPage(this.id, {super.key});

  final String id;

  @override
  ConsumerState<ReferralPage> createState() => _ReferralPageState();
}

class _ReferralPageState extends ConsumerState<ReferralPage> {
  final _form = GlobalKey<FormState>();
  final _fields = GlobalKey<ReferralFieldsState>();

  Future<void> _save(Doc<TechClient> client) async {
    if (!_form.currentState!.validate()) return;
    final saved = await attempt(
      context,
      () async => ref.read(clientActionsProvider).changeReferral(client, _fields.currentState!.answer),
    );
    if (saved && mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) => AsyncDocs(
    value: ref.watch(clientsProvider),
    builder: (context, clients) {
      final client = clients.find(widget.id);
      if (client == null) return const MissingPage('Este cliente já não existe.');
      return FormScaffold(
        title: client.value.name,
        action: TechStrings.save,
        onAction: () => unawaited(_save(client)),
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: ReferralFields(
              key: _fields,
              clients: clients,
              initial: client.value.referral.answer,
              clientId: client.id,
            ),
          ),
        ),
      );
    },
  );
}
