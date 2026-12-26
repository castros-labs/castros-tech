import 'package:castros_contracts/castros_contracts.dart';
import 'package:castros_core/castros_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/strings.dart';
import '../../app/widgets/missing_page.dart';
import '../../domain/devices/unlock_pattern.dart';
import 'pattern_grid.dart';

/// Sets the unlock code of a device (RF-TECH-74). It never shows the one that is stored.
class UnlockCodePage extends ConsumerStatefulWidget {
  const UnlockCodePage(this.deviceId, {super.key});

  final String deviceId;

  @override
  ConsumerState<UnlockCodePage> createState() => _UnlockCodePageState();
}

class _UnlockCodePageState extends ConsumerState<UnlockCodePage> {
  final _form = GlobalKey<FormState>();
  final _code = TextEditingController();
  TechUnlockCodeType _type = TechUnlockCodeType.pin;
  List<int> _path = const [];
  bool _isTooShort = false;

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

  void _save(Doc<TechDevice> device) {
    final isPattern = _type == TechUnlockCodeType.pattern;
    if (isPattern && _path.length < UnlockPattern.minDots) {
      setState(() => _isTooShort = true);
      return;
    }
    if (!isPattern && !_form.currentState!.validate()) return;
    ref.read(deviceActionsProvider).setCode(device, _type, isPattern ? UnlockPattern.encode(_path) : _code.text);
    context.pop();
  }

  @override
  Widget build(BuildContext context) => AsyncDocs(
    value: ref.watch(devicesProvider),
    builder: (context, devices) {
      final device = devices.find(widget.deviceId);
      if (device == null) return const MissingPage('Este equipamento já não existe.');
      return FormScaffold(
        title: 'Código de desbloqueio',
        action: TechStrings.save,
        onAction: () => _save(device),
        child: ListView(
          padding: const EdgeInsets.all(16),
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
        ),
      );
    },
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
