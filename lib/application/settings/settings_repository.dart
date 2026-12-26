import 'package:castros_contracts/castros_contracts.dart';

abstract interface class SettingsRepository {
  Stream<TechSettings> watchSettings();

  /// Leaves an entry in the audit log (RF-HUB-38).
  void setSecurity(TechSecurity security);
  void setPricing(TechPricing pricing);
}
