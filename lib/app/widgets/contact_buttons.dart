import 'package:castros_core/castros_core.dart';
import 'package:material_ui/material_ui.dart';

/// WhatsApp and phone call. Nothing is sent by the app: it only opens them.
class ContactButtons extends StatelessWidget {
  const ContactButtons(this.phoneE164, {super.key});

  final String phoneE164;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
    child: Wrap(
      spacing: 12,
      runSpacing: 8,
      children: [
        FilledButton.icon(
          onPressed: () => openWhatsApp(context, phoneE164),
          icon: const Icon(Icons.chat_outlined),
          label: const Text('WhatsApp'),
        ),
        FilledButton.tonalIcon(
          onPressed: () => openOutside(context, Uri(scheme: 'tel', path: phoneE164)),
          icon: const Icon(Icons.call_outlined),
          label: const Text('Ligar'),
        ),
      ],
    ),
  );
}

/// With [text] already written, for the owner to send. Spaces go as %20, as WhatsApp documents.
Future<void> openWhatsApp(BuildContext context, String phoneE164, {String? text}) => openOutside(
  context,
  Uri.https('wa.me', phoneE164.substring(1)).replace(query: text == null ? null : 'text=${Uri.encodeComponent(text)}'),
);

/// Any link, in the app of the phone that handles it.
Future<void> openOutside(BuildContext context, Uri link) async {
  if (await openLink(link) || !context.mounted) return;
  showMessage(context, 'Não há nenhuma app neste telemóvel para isso.');
}
