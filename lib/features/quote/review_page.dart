import 'package:castros_contracts/castros_contracts.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/strings.dart';
import '../../app/widgets/quote_views.dart';

typedef ReviewResult = ({TechQuoteChannel channel, String? reason});

/// The quote as the client sees it, and how it reaches them. It can be shown to the client: nothing
/// internal gets here.
class ReviewPage extends StatefulWidget {
  const ReviewPage({
    super.key,
    required this.quote,
    required this.hasPhone,
    required this.needsReason,
    required this.leftOut,
  });

  final TechQuote quote;
  final bool hasPhone;

  /// It replaces one the client had accepted.
  final bool needsReason;

  /// Parts already bought, or here, that are not in this quote.
  final List<String> leftOut;

  @override
  State<ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends State<ReviewPage> {
  final _form = GlobalKey<FormState>();
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  void _send(TechQuoteChannel channel) {
    if (!_form.currentState!.validate()) return;
    Navigator.pop<ReviewResult>(context, (channel: channel, reason: widget.needsReason ? _reason.text : null));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Rever orçamento')),
    body: Form(
      key: _form,
      child: ListView(
        padding: const EdgeInsets.only(top: 8, bottom: 24),
        children: [
          ClientQuoteView(widget.quote),
          const Padding(padding: EdgeInsets.fromLTRB(16, 8, 16, 16), child: Text('O orçamento é gratuito.')),
          if (widget.needsReason)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: TextFormField(
                controller: _reason,
                maxLength: 140,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Porque mudou?',
                  helperText: 'Fica no histórico, com o total aprovado antes. ${TechStrings.noPersonalData}',
                  helperMaxLines: 3,
                  counterText: '',
                ),
                validator: (text) => (text ?? '').trim().isEmpty ? TechStrings.required : null,
              ),
            ),
          if (widget.leftOut.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Text(
                'Já foi comprado ou já chegou, e não está neste orçamento: ${widget.leftOut.join(', ')}. '
                'Se o cliente aprovar, fica na reparação sem ser cobrado.',
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FilledButton.icon(
                  onPressed: widget.hasPhone ? () => _send(TechQuoteChannel.whatsapp) : null,
                  icon: const Icon(Icons.chat_outlined),
                  label: const Text('Enviar por WhatsApp'),
                ),
                if (!widget.hasPhone) const Text('O cliente não tem telefone na ficha.'),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => _send(TechQuoteChannel.call),
                  icon: const Icon(Icons.call_outlined),
                  label: const Text('Disse por chamada'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => _send(TechQuoteChannel.inPerson),
                  icon: const Icon(Icons.person_outline),
                  label: const Text('Disse pessoalmente'),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
