import 'package:castros_contracts/castros_contracts.dart';

/// Where a file goes in the owner's Google Drive.
typedef FilePlace = ({String folder, String name});

/// Photos of a work order (RF-TECH-34; `photoRoom` and `names` of `tech-documents.json`).
abstract final class PhotoRules {
  static const max = 20;

  /// How many of [adding] still fit in a work order that has [count].
  static int room(int count, {required int adding}) => adding.clamp(0, (max - count).clamp(0, max));

  static String folder(String woNumber) => 'Tech/WO/$woNumber';

  static FilePlace place(String woNumber, String photoId, DateTime takenAt) {
    final at = takenAt.toLocal();
    String two(int value) => '$value'.padLeft(2, '0');
    final day = LisbonDate(at.year, at.month, at.day);
    final time = '${two(at.hour)}${two(at.minute)}${two(at.second)}';
    // Two in the same second still have different names.
    return (folder: folder(woNumber), name: '${woNumber}_${day}_${time}_${photoId.substring(photoId.length - 4)}.jpg');
  }

  /// What a photo added now most likely shows.
  static TechPhotoKind suggested(TechWorkOrderStatus status) => switch (status) {
    TechWorkOrderStatus.received || TechWorkOrderStatus.inWarranty => TechPhotoKind.intake,
    TechWorkOrderStatus.ready || TechWorkOrderStatus.delivered => TechPhotoKind.output,
    _ => TechPhotoKind.during,
  };
}
