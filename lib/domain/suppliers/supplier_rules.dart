import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/doc.dart';

/// Where the parts come from (RF-TECH-81).
abstract final class SupplierRules {
  static final _spaces = RegExp(r'\s+');

  static String cleanName(String name) => name.trim().replaceAll(_spaces, ' ');

  /// Another one with the same name, archived or not.
  static bool isTaken(Iterable<Doc<TechSupplier>> suppliers, String name, {String? except}) {
    final wanted = normalizeText(name);
    return suppliers.any((other) => other.id != except && normalizeText(other.value.name) == wanted);
  }

  /// "fornecedor.example" also opens. Null when it is not a link.
  static Uri? link(String? text) {
    final typed = (text ?? '').trim();
    if (typed.isEmpty || typed.contains(' ')) return null;
    final uri = Uri.tryParse(typed.contains('://') ? typed : 'https://$typed');
    return uri != null && (uri.isScheme('https') || uri.isScheme('http')) && uri.host.contains('.') ? uri : null;
  }
}
