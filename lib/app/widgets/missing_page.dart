import 'package:material_ui/material_ui.dart';

/// A document deleted on another device while its page was open, or from an old link.
class MissingPage extends StatelessWidget {
  const MissingPage(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(),
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Text(text, textAlign: TextAlign.center),
      ),
    ),
  );
}
