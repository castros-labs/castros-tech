import 'dart:async';

import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/doc.dart';

import '../../domain/refusal.dart';
import 'work_order_repository.dart';

/// Gives the final number to the work orders that reached the server, one at a time, the oldest
/// first (RF-TECH-07). Without a connection it tries again later.
final class Numbering {
  Numbering(this._repository, {required this._onError});

  static const _retry = Duration(seconds: 30);

  final WorkOrderRepository _repository;
  final void Function(Object error) _onError;

  List<String> _waiting = const [];
  Timer? _timer;
  bool _isRunning = false;
  bool _isDisposed = false;

  /// Called with every version of the list.
  void update(DocList<TechWorkOrder> orders) {
    final waiting = [
      // Until the server has it there is nothing to number.
      ...orders.docs.where((order) => !order.pending && order.value.numberStatus == TechNumberStatus.provisional),
    ]..sort((a, b) => _created(a).compareTo(_created(b)));
    _waiting = [for (final order in waiting) order.id];
    if (_waiting.isNotEmpty) unawaited(_run());
  }

  /// Also when the app comes back to the front.
  Future<void> _run() async {
    if (_isRunning || _isDisposed) return;
    _isRunning = true;
    _timer?.cancel();
    final done = <String>{};
    try {
      while (!_isDisposed) {
        final id = _waiting.where((id) => !done.contains(id)).firstOrNull;
        if (id == null) break;
        await _repository.assignNumber(id);
        done.add(id);
      }
    } on Object catch (error) {
      if (error is! RefusedException) _onError(error);
      if (!_isDisposed) _timer = Timer(_retry, () => unawaited(_run()));
    } finally {
      _isRunning = false;
    }
  }

  void dispose() {
    _isDisposed = true;
    _timer?.cancel();
  }

  static DateTime _created(Doc<TechWorkOrder> order) => order.createdAt ?? order.value.lastStatusChangeAt;
}
