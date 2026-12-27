import 'dart:async';
import 'dart:io';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

typedef LostPhotos = ({String orderId, TechPhotoKind kind, List<File> shots});

/// The camera and the gallery of the phone. Each photo comes as a copy in the cache.
class PhotoPicker {
  PhotoPicker(this._prefs);

  static const _key = 'tech.camera';

  final SharedPreferences _prefs;
  final _picker = ImagePicker();

  /// Null when the owner goes back. Android can close the app while the camera is open: what it was for
  /// is written down, for [lost]. Throws a `PlatformException` when there is no camera.
  Future<File?> shoot(String orderId, TechPhotoKind kind) async {
    await _prefs.setString(_key, '$orderId/${kind.wire}');
    try {
      return _file(await _picker.pickImage(source: ImageSource.camera, requestFullMetadata: false));
    } finally {
      await _prefs.remove(_key);
    }
  }

  Future<List<File>> choose({required int max}) async {
    // More than one at a time needs a limit of two or more.
    if (max > 1) {
      final chosen = await _picker.pickMultiImage(limit: max, requestFullMetadata: false);
      return [for (final file in chosen) File(file.path)];
    }
    return [?_file(await _picker.pickImage(source: ImageSource.gallery, requestFullMetadata: false))];
  }

  /// The photo that the camera took while the app was closed. Asked once, when the app opens.
  Future<LostPhotos?> lost() async {
    final [orderId, wire, ...] = [...?_prefs.getString(_key)?.split('/'), '', ''];
    if (orderId.isEmpty) return null;
    await _prefs.remove(_key);
    final found = await _picker.retrieveLostData();
    final kind = TechPhotoKind.values.where((kind) => kind.wire == wire).firstOrNull;
    final shots = [for (final file in found.files ?? const <XFile>[]) File(file.path)];
    return kind == null || shots.isEmpty ? null : (orderId: orderId, kind: kind, shots: shots);
  }

  static File? _file(XFile? file) => file == null ? null : File(file.path);
}
