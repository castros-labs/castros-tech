import 'package:castros_contracts/castros_contracts.dart';

import '../../domain/payments/funding_rules.dart';

abstract interface class SettingsRepository {
  Stream<TechSettings> watchSettings();

  /// Leaves an entry in the audit log (RF-HUB-38).
  void setSecurity(TechSecurity security);
  void setPricing(TechPricing pricing);
  void setFunding(Funding funding);
  void setAlerts(TechAlerts days);
  void setDocuments(TechDocumentSettings documents);
}
