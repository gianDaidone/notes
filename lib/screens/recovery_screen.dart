import 'package:flutter/material.dart';

import '../core/crypto.dart';
import '../core/theme.dart';
import '../core/validators.dart';
import '../state/app_scope.dart';
import '../state/biometrics.dart';
import '../widgets/dialogs.dart';
import '../widgets/pin_pad.dart';
import '../widgets/recovery_code_field.dart';

enum _Step { identify, create, confirm }

/// PIN dimenticato: ci si fa riconoscere con il codice o con la biometria e si
/// sceglie un nuovo PIN.
class RecoveryScreen extends StatefulWidget {
  const RecoveryScreen({super.key});

  @override
  State<RecoveryScreen> createState() => _RecoveryScreenState();
}

class _RecoveryScreenState extends State<RecoveryScreen> {
  late final _auth = AppScope.of(context).auth;
  final _code = TextEditingController();
  _Step _step = _Step.identify;
  String _newPin = '';
  String? _error;

  @override
  void initState() {
    super.initState();
    _auth.cancelRecovery();
  }

  @override
  void dispose() {
    _auth.cancelRecovery();
    _code.dispose();
    super.dispose();
  }

  void _goTo(_Step step, [String? error]) => setState(() {
    _step = step;
    _error = error;
  });

  Future<void> _useCode() async {
    FocusScope.of(context).unfocus();
    final ok = await _auth.recoverWithCode(_code.text);
    if (!mounted) return;
    ok
        ? _goTo(_Step.create)
        : _goTo(_Step.identify, 'Codice errato. Controlla i caratteri.');
  }

  Future<void> _useBiometrics() async {
    try {
      final ok = await _auth.recoverWithBiometrics();
      if (ok && mounted) _goTo(_Step.create);
    } on BiometricsInvalidated {
      if (mounted) {
        _goTo(
          _Step.identify,
          'La biometria del dispositivo è cambiata e non è più utilizzabile.',
        );
      }
    }
  }

  Future<void> _submitPin(String pin) async {
    if (_step == _Step.create) {
      final error = validatePin(pin);
      if (error != null) return _goTo(_Step.create, error);
      _newPin = pin;
      return _goTo(_Step.confirm);
    }
    if (pin != _newPin) {
      return _goTo(_Step.create, 'I due PIN sono diversi. Riprova.');
    }
    try {
      final ok = await _auth.resetPin(pin);
      if (!mounted) return;
      if (!ok) {
        return _goTo(_Step.identify, 'È passato troppo tempo. Ricomincia.');
      }
      showSnack(context, 'PIN cambiato');
      Navigator.pop(context);
    } catch (_) {
      if (mounted) _goTo(_Step.create, 'PIN non cambiato. Riprova.');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: _step == _Step.identify ? const Text('PIN dimenticato') : null,
    ),
    body: SafeArea(
      top: false,
      child: ListenableBuilder(
        listenable: _auth,
        builder: (context, _) => _step == _Step.identify
            ? _identify(context)
            : PinPad(
                title: _step == _Step.create
                    ? 'Nuovo PIN'
                    : 'Ripeti il nuovo PIN',
                message: _error,
                isError: true,
                isBusy: _auth.isBusy,
                onSubmit: _submitPin,
              ),
      ),
    ),
  );

  Widget _identify(BuildContext context) {
    final c = context.colors;
    final hasCode = _auth.hasRecoveryCode;
    final hasBiometrics = _auth.biometricsEnabled;
    final intro = switch ((hasCode, hasBiometrics)) {
      (true, true) =>
        'Usa il codice di recupero o la biometria, poi scegli un nuovo PIN. '
            'I dati restano al loro posto.',
      (true, false) =>
        'Inserisci il codice di recupero, poi scegli un nuovo PIN. I dati '
            'restano al loro posto.',
      (false, true) =>
        'Usa impronta o volto, poi scegli un nuovo PIN. I dati restano al '
            'loro posto.',
      (false, false) =>
        'Su questo telefono non ci sono né un codice di recupero né lo sblocco '
            'biometrico: senza PIN i dati non si possono aprire.',
    };
    return ListView(
      padding: const EdgeInsets.all(pagePadding),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
          child: Text(
            intro,
            style: context.text.bodyLarge!.copyWith(color: c.onSurfaceVariant),
          ),
        ),
        if (hasCode) ...[
          RecoveryCodeField(controller: _code),
          const SizedBox(height: 16),
        ],
        if (_error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
            child: Semantics(
              liveRegion: true,
              child: Text(
                _error!,
                style: context.text.bodyMedium!.copyWith(color: c.error),
              ),
            ),
          ),
        if (hasCode)
          ValueListenableBuilder(
            valueListenable: _code,
            builder: (context, value, _) => FilledButton(
              onPressed:
                  _auth.isBusy ||
                      normalizeRecoveryCode(value.text).length !=
                          recoveryCodeLength
                  ? null
                  : _useCode,
              child: const Text('Continua'),
            ),
          ),
        if (hasBiometrics) ...[
          const SizedBox(height: 8),
          FilledButton.tonalIcon(
            onPressed: _auth.isBusy ? null : _useBiometrics,
            icon: const Icon(Icons.fingerprint_rounded),
            label: const Text('Usa impronta o volto'),
          ),
        ],
      ],
    );
  }
}
