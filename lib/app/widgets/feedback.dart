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

/// Why [what] did not come from the Drive, such as "a fotografia".
String driveFailure(Object error, String what) => switch (error) {
  DriveException(failure: DriveFailure.unauthorized) => 'Falta autorizar o Google Drive.',
  DriveException(failure: DriveFailure.transient) => 'Sem ligação: $what está no Google Drive.',
  DriveException(code: 404) => 'Já não está no Google Drive.',
  _ => 'Não foi possível abrir $what.',
};
