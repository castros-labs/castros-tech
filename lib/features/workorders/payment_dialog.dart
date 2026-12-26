import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/strings.dart';
import '../../app/widgets/date_field.dart';
import '../../application/payments/payment_actions.dart';
import '../../domain/payments/payment_rules.dart';
import '../../domain/workorders/work_order_rules.dart';

/// What the owner decided about a payment. Without a draft, it is annulled.
typedef PaymentAnswer = ({PaymentDraft? draft});

/// Records or corrects money received from the client or given back (RF-TECH-25, 27).
class PaymentDialog extends StatefulWidget {
  const PaymentDialog(this.order, {super.key, this.payment, this.intro});

  final TechWorkOrder order;

  /// The one to correct.
  final TechPayment? payment;

  /// Why it is asked now.
  final String? intro;

  @override
  State<PaymentDialog> createState() => _PaymentDialogState();
}

class _PaymentDialogState extends State<PaymentDialog> {
  final _form = GlobalKey<FormState>();
  late final _before = widget.payment;
  late final _isClosed = widget.order.status == WoStatus.closed;
  late final _summary = PaymentRules.summary(widget.order);

  /// Paid by the client without counting the one being corrected.
  late final _paid = _summary.paid - (_before == null ? Money.zero : PaymentRules.signed(_before));
  late final _due = switch (_isClosed ? null : widget.order.finalPriceCents) {
    final price? when price > _paid => price - _paid,
    _ => null,
  };

  late TechPaymentKind _kind =
      _before?.kind ??
      (_isClosed
          ? TechPaymentKind.refund
          : WorkOrderRules.isOpen(widget.order.status) && widget.order.status != WoStatus.ready
          ? TechPaymentKind.deposit
          : TechPaymentKind.payment);
  late TechPaymentMethod? _method = _before?.method;
  late Money? _amount = _before?.amountCents ?? _proposed;
  late LisbonDate _on = _before?.receivedOn ?? today();

  Money? get _proposed => switch (_kind) {
    TechPaymentKind.payment => _due,
    TechPaymentKind.refund when _isClosed && _paid.isPositive => _paid,
    _ => null,
  };

  String? get _hint {
    final amount = _amount;
    if (_kind == TechPaymentKind.refund) return 'O cliente pagou ${PtFormat.money(_paid)}.';
    final price = _isClosed ? null : widget.order.finalPriceCents;
    if (price == null || amount == null) return null;
    final rest = price - _paid - amount;
    if (rest.isNegative) return 'São ${PtFormat.money(-rest)} a mais do que o valor da reparação.';
    return rest.isZero ? 'Fica pago.' : 'Ficam a faltar ${PtFormat.money(rest)}.';
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop<PaymentAnswer>(context, (draft: (kind: _kind, amount: _amount!, method: _method!, on: _on)));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(_before == null ? 'Registar movimento' : 'Corrigir movimento'),
    scrollable: true,
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.intro case final intro?) ...[Text(intro), const SizedBox(height: 12)],
          _Choice<TechPaymentKind>(
            label: 'Tipo',
            options: {
              for (final MapEntry(key: kind, value: label) in TechStrings.paymentKinds.entries)
                // Nothing to give back yet.
                if (kind != TechPaymentKind.refund || _paid.isPositive || _before?.kind == kind) kind: label,
            },
            value: _kind,
            onChanged: (kind) => setState(() => _kind = kind),
          ),
          const SizedBox(height: 12),
          EuroField(
            label: 'Valor',
            initialValue: _amount,
            autofocus: _amount == null,
            onChanged: (amount) => setState(() => _amount = amount),
            validator: (amount) => !amount.isPositive
                ? 'Indique um valor maior do que zero.'
                : _kind == TechPaymentKind.refund && amount > _paid
                ? 'Não pode devolver mais do que recebeu.'
                : null,
          ),
          if (_hint case final hint?) Padding(padding: const EdgeInsets.only(top: 4), child: Text(hint)),
          const SizedBox(height: 12),
          _Choice<TechPaymentMethod>(
            label: 'Método',
            options: TechStrings.paymentMethods,
            value: _method,
            error: 'Escolha o método.',
            onChanged: (method) => setState(() => _method = method),
          ),
          DateField(
            label: _kind == TechPaymentKind.refund ? 'Devolvido a' : 'Recebido a',
            value: _on,
            first: widget.order.receivedOn,
            onChanged: (on) => setState(() => _on = on),
          ),
        ],
      ),
    ),
    actions: [
      if (_before != null)
        TextButton(
          onPressed: () => Navigator.pop<PaymentAnswer>(context, (draft: null)),
          child: const Text('Anular movimento'),
        ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(widget.intro == null ? CoreStrings.cancel : 'Agora não'),
      ),
      FilledButton(onPressed: _save, child: const Text(TechStrings.save)),
    ],
  );
}

/// One of a few options. They go to the next line when the text is large.
class _Choice<T extends Object> extends StatelessWidget {
  const _Choice({required this.label, required this.options, required this.value, required this.onChanged, this.error});

  final String label;
  final Map<T, String> options;
  final T? value;
  final ValueChanged<T> onChanged;
  final String? error;

  @override
  Widget build(BuildContext context) => FormField<T>(
    initialValue: value,
    validator: (_) => value == null ? error : null,
    builder: (field) {
      final ThemeData(:colorScheme, :textTheme) = Theme.of(context);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: textTheme.bodySmall?.copyWith(color: colorScheme.onSurfaceVariant)),
          Wrap(
            spacing: 8,
            children: [
              for (final MapEntry(key: option, value: text) in options.entries)
                ChoiceChip(
                  label: Text(text),
                  selected: option == value,
                  onSelected: (_) {
                    onChanged(option);
                    field
                      ..didChange(option)
                      ..reset();
                  },
                ),
            ],
          ),
          if (field.hasError && value == null)
            Text(field.errorText!, style: textTheme.bodySmall?.copyWith(color: colorScheme.error)),
        ],
      );
    },
  );
}
