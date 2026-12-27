import 'package:material_ui/material_ui.dart';

import '../../domain/workorders/bench_filter.dart';

IconData benchFilterIcon(BenchFilter filter) => switch (filter) {
  BenchFilter.ready => Icons.check_circle_outline,
  BenchFilter.unpaid || BenchFilter.receivable => Icons.payments_outlined,
  BenchFilter.depositToRefund => Icons.undo,
  BenchFilter.late => Icons.local_shipping_outlined,
  BenchFilter.arriving => Icons.event_available_outlined,
  BenchFilter.stalled => Icons.hourglass_empty,
  BenchFilter.undecided => Icons.inventory_2_outlined,
  BenchFilter.refunds => Icons.assignment_return_outlined,
};
