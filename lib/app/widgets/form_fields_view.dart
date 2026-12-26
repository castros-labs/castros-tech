import 'package:material_ui/material_ui.dart';

/// Scrolling fields of a [Form]. A [ListView] drops the ones out of sight, and the form would be
/// saved without checking them.
class FormFieldsView extends StatelessWidget {
  const FormFieldsView({super.key, required this.padding, required this.children});

  final EdgeInsets padding;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: padding,
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
  );
}
