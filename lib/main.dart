import 'package:castros_core/castros_core.dart';

import 'app/app.dart';
import 'data/firestore/file_target.dart';

/// One entry point for both flavors: the environment comes from
/// `--dart-define-from-file=env/<flavor>.json` (see dart-defines.example.json).
Future<void> main() => bootstrapCastrosApp(module: CastrosModule.tech, app: const TechApp(), uploadWorker: sendFiles);

/// Started by Android, also with the app closed.
@pragma('vm:entry-point')
void sendFiles() => DriveUploads.runWorker(() => const FileTarget());
