import 'package:flutter/material.dart';

import '../state/app_scope.dart';
import '../state/biometrics.dart';
import '../state/lockout_controller.dart';
import '../widgets/pin_pad.dart';
import 'recovery_screen.dart';

class LockScreen extends StatefulWidget {
  const LockScreen({super.key});

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  late final _scope = AppScope.of(context);
  late final _auth = _scope.auth;
  late final _lockout = LockoutController(_scope.store);
  late final Future<void> _loaded = _lockout.load();
  String? _error;
  bool _prompting = false;

  @override
  void initState() {
    super.initState();
    _loaded;
    if (_auth.biometricsEnabled && _auth.askBiometricsOnLock) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _useBiometrics());
    }
  }

  @override
  void dispose() {
    _lockout.dispose();
    super.dispose();
  }

  Future<void> _useBiometrics() async {
    if (_prompting) return;
    _prompting = true;
    try {
      if (await _auth.unlockWithBiometrics()) await _lockout.reset();
    } on BiometricsInvalidated {
      if (mounted) {
        setState(
          () => _error =
              'La biometria del dispositivo è cambiata. Entra con il PIN e '
              'riattivala dalle impostazioni.',
        );
      }
    } finally {
      _prompting = false;
    }
  }

  Future<void> _submit(String pin) async {
    await _loaded;
    if (!mounted || _lockout.isLockedOut) return;
    setState(() => _error = null);
    final success = await _auth.unlock(pin);
    // Il conteggio va salvato anche se la schermata nel frattempo è chiusa.
    if (success) return _lockout.reset();
    if (mounted) setState(() => _error = 'PIN errato. Riprova.');
    await _lockout.recordFailedAttempt();
  }

  String get _wait {
    final total = (_lockout.remaining.inMilliseconds / 1000).ceil();
    final minutes = total ~/ 60;
    final seconds = total % 60;
    return 'Troppi tentativi. Riprova tra '
        '${minutes > 0 ? '$minutes min ' : ''}$seconds s.';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: ListenableBuilder(
        listenable: Listenable.merge([_lockout, _auth]),
        builder: (context, _) => PinPad(
          title: 'Inserisci il PIN',
          message: _lockout.isLockedOut ? _wait : _error,
          isError: _lockout.isLockedOut || _error != null,
          isBusy: _auth.isBusy,
          isDisabled: _lockout.isLockedOut,
          onSubmit: _submit,
          onBiometrics: _auth.biometricsEnabled ? _useBiometrics : null,
          onForgot: () => Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => const RecoveryScreen()),
          ),
        ),
      ),
    ),
  );
}
