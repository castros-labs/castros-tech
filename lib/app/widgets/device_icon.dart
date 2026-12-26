import 'package:castros_contracts/castros_contracts.dart';
import 'package:material_ui/material_ui.dart';

IconData deviceIcon(DeviceCategory category) => switch (category) {
  DeviceCategory.phone => Icons.smartphone,
  DeviceCategory.laptop => Icons.laptop,
  DeviceCategory.desktop => Icons.desktop_windows_outlined,
  DeviceCategory.tablet => Icons.tablet_android,
  DeviceCategory.smartwatch => Icons.watch_outlined,
  DeviceCategory.console => Icons.sports_esports_outlined,
  DeviceCategory.accessory => Icons.headphones_outlined,
  DeviceCategory.other => Icons.devices_other,
};
