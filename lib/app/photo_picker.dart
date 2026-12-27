import 'dart:async';
import 'dart:io';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:file_selector/file_selector.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

typedef LostPhotos = ({String orderId, TechPhotoKind kind, List<File> shots});

/// The camera, the gallery and the files of the phone. Each one comes as a copy in the cache.
class PhotoPicker {
  PhotoPicker(this._prefs);

  static const _key = 'tech.camera';
  static const _invoices = XTypeGroup(label: 'Faturas', mimeTypes: ['application/pdf', 'image/*']);

  final SharedPreferences _prefs;
  final _picker = ImagePicker();

  /// Null when the owner goes back. Android can close the app while the camera is open: what it was for
  /// is written down, for [lost]. Throws a `PlatformException` when there is no camera.
  Future<File?> shoot(String orderId, TechPhotoKind kind) => _shoot('$orderId/${kind.wire}');

  /// A page of an invoice. One taken while the app was closed is thrown away: what was being filled in
  /// is gone too.
  Future<File?> shootPage() => _shoot('invoice');

  /// The fault of a part. Like a page, one taken while the app was closed is thrown away.
  Future<File?> shootVideo() => _shoot('claim', isVideo: true);
  Future<File?> chooseVideo() async => _file(await _picker.pickVideo(source: ImageSource.gallery));

  Future<File?> _shoot(String of, {bool isVideo = false}) async {
    await _prefs.setString(_key, of);
    try {
      return _file(
        isVideo
            ? await _picker.pickVideo(source: ImageSource.camera)
            : await _picker.pickImage(source: ImageSource.camera, requestFullMetadata: false),
      );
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

  /// A PDF or an image. Null when the owner goes back.
  Future<File?> chooseInvoice() async => _file(await openFile(acceptedTypeGroups: const [_invoices]));

  /// The photo that the camera took while the app was closed. Asked once, when the app opens.
  Future<LostPhotos?> lost() async {
    final [orderId, wire, ...] = [...?_prefs.getString(_key)?.split('/'), '', ''];
    if (orderId.isEmpty) return null;
    await _prefs.remove(_key);
    final found = await _picker.retrieveLostData();
    final kind = TechPhotoKind.values.where((kind) => kind.wire == wire).firstOrNull;
    final shots = [for (final file in found.files ?? const <XFile>[]) File(file.path)];
    if (kind == null) {
      for (final shot in shots) {
        await shot.delete();
      }
      return null;
    }
    return shots.isEmpty ? null : (orderId: orderId, kind: kind, shots: shots);
  }

  static File? _file(XFile? file) => file == null ? null : File(file.path);
}
