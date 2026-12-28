import 'package:flutter/material.dart';

import '../core/validators.dart';
import '../state/app_scope.dart';
import '../widgets/pin_pad.dart';
import 'recovery_screen.dart';

enum _Step {
  current('PIN attuale'),
  create('Nuovo PIN'),
  confirm('Ripeti il nuovo PIN');

  const _Step(this.title);

  final String title;
}

/// Restituisce true quando il PIN è stato cambiato.
class ChangePinScreen extends StatefulWidget {
  const ChangePinScreen({super.key});

  @override
  State<ChangePinScreen> createState() => _ChangePinScreenState();
}

class _ChangePinScreenState extends State<ChangePinScreen> {
  late final _auth = AppScope.of(context).auth;
  _Step _step = _Step.current;
  String _oldPin = '';
  String _newPin = '';
  String? _error;

  void _goTo(_Step step, [String? error]) => setState(() {
    _step = step;
    _error = error;
  });

  Future<void> _submit(String pin) async {
    switch (_step) {
      case _Step.current:
        _oldPin = pin;
        _goTo(_Step.create);
      case _Step.create:
        final error = validatePin(pin);
        if (error != null) return _goTo(_Step.create, error);
        _newPin = pin;
        _goTo(_Step.confirm);
      case _Step.confirm:
        if (pin != _newPin) {
          return _goTo(_Step.create, 'I due PIN sono diversi. Riprova.');
        }
        await _change();
    }
  }

  Future<void> _change() async {
    try {
      final success = await _auth.changePin(_oldPin, _newPin);
      if (!mounted) return;
      if (success) return Navigator.pop(context, true);
      _goTo(_Step.current, 'Il PIN attuale non è corretto. Riprova.');
    } catch (_) {
      if (mounted) _goTo(_Step.current, 'PIN non cambiato. Riprova.');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(),
    body: SafeArea(
      top: false,
      child: ListenableBuilder(
        listenable: _auth,
        builder: (context, _) => PinPad(
          title: _step.title,
          message: _error,
          isError: true,
          isBusy: _auth.isBusy,
          onSubmit: _submit,
          onForgot: _step != _Step.current
              ? null
              : () => Navigator.pushReplacement(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => const RecoveryScreen(),
                  ),
                ),
        ),
      ),
    ),
  );
}
