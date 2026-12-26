import 'package:castros_core/castros_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/refusal.dart';
import '../strings.dart';

/// Runs a change. A refusal is shown to the owner and returns false.
Future<bool> attempt(BuildContext context, Future<void> Function() change) async {
  try {
    await change();
    return true;
  } on RefusedException catch (refused) {
    if (context.mounted) showMessage(context, TechStrings.refusal(refused.refusal));
    return false;
  }
}
