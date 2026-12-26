import 'package:castros_contracts/castros_contracts.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../application/devices/device_actions.dart';
import '../../domain/devices/unlock_pattern.dart';
import '../strings.dart';
import 'pattern_grid.dart';

/// Asks for an unlock code: PIN, password or pattern (RF-TECH-74). It never shows the one that is
/// stored.
class UnlockCodeFields extends StatefulWidget {
  const UnlockCodeFields({super.key});

  @override
  State<UnlockCodeFields> createState() => UnlockCodeFieldsState();
}

class UnlockCodeFieldsState extends State<UnlockCodeFields> {
  final _form = GlobalKey<FormState>();
  final _code = TextEditingController();
  TechUnlockCodeType _type = TechUnlockCodeType.pin;
  List<int> _path = const [];
  bool _isTooShort = false;

  /// Null when it is not complete, with the reason on the screen.
  UnlockCodeDraft? validated() {
    if (_type == TechUnlockCodeType.pattern) {
      if (_path.length >= UnlockPattern.minDots) return (type: _type, value: UnlockPattern.encode(_path));
      setState(() => _isTooShort = true);
      return null;
    }
    return _form.currentState!.validate() ? (type: _type, value: _code.text) : null;
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _choose(TechUnlockCodeType type) => setState(() {
    _type = type;
    _code.clear();
    _path = const [];
    _isTooShort = false;
  });

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SegmentedButton<TechUnlockCodeType>(
        segments: [
          for (final MapEntry(key: type, value: label) in TechStrings.codeTypes.entries)
            ButtonSegment(value: type, label: Text(label)),
        ],
        selected: {_type},
        showSelectedIcon: false,
        onSelectionChanged: (types) => _choose(types.single),
      ),
      const SizedBox(height: 24),
      if (_type == TechUnlockCodeType.pattern) ..._pattern(context) else _text(),
    ],
  );

  Widget _text() {
    final isPin = _type == TechUnlockCodeType.pin;
    return Form(
      key: _form,
      child: TextFormField(
        key: ValueKey(_type),
        controller: _code,
        autofocus: true,
        maxLength: 64,
        keyboardType: isPin ? TextInputType.number : TextInputType.visiblePassword,
        inputFormatters: [if (isPin) FilteringTextInputFormatter.digitsOnly],
        // Nothing for the clipboard or for what the keyboard learns.
        enableInteractiveSelection: false,
        contextMenuBuilder: null,
        enableIMEPersonalizedLearning: false,
        enableSuggestions: false,
        autocorrect: false,
        decoration: InputDecoration(labelText: TechStrings.codeTypes[_type], counterText: ''),
        validator: (text) => (text ?? '').trim().isEmpty ? TechStrings.required : null,
      ),
    );
  }

  List<Widget> _pattern(BuildContext context) {
    final theme = Theme.of(context);
    return [
      const Text('Desenhe o padrão com o dedo.', textAlign: TextAlign.center),
      const SizedBox(height: 16),
      Center(
        child: PatternGrid(
          path: _path,
          onChanged: (path) => setState(() {
            _path = path;
            _isTooShort = false;
          }),
        ),
      ),
      const SizedBox(height: 8),
      if (_isTooShort)
        Text(
          'O padrão tem de ligar pelo menos ${UnlockPattern.minDots} pontos.',
          textAlign: TextAlign.center,
          style: TextStyle(color: theme.colorScheme.error),
        ),
      TextButton(onPressed: _path.isEmpty ? null : () => setState(() => _path = const []), child: const Text('Limpar')),
    ];
  }
}
