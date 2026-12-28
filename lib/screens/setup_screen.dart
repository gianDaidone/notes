import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../core/validators.dart';
import '../state/app_scope.dart';
import '../widgets/pin_pad.dart';

/// Primo avvio: creazione e conferma del PIN.
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key});

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  /// Null finché si sta creando il PIN, poi si passa alla conferma.
  String? _firstPin;
  String? _error;

  Future<void> _submit(String pin) async {
    final first = _firstPin;
    if (first == null) {
      final error = validatePin(pin);
      setState(() {
        _error = error;
        if (error == null) _firstPin = pin;
      });
      return;
    }
    if (pin != first) {
      setState(() {
        _firstPin = null;
        _error = 'I due PIN sono diversi. Creane uno di nuovo.';
      });
      return;
    }
    setState(() => _error = null);
    try {
      // Al termine cambia lo stato e l'app passa alla schermata successiva.
      await AppScope.of(context).auth.setupPin(pin);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'PIN non salvato. Inseriscilo di nuovo.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = AppScope.of(context).auth;
    final confirming = _firstPin != null;
    return Scaffold(
      body: SafeArea(
        child: ListenableBuilder(
          listenable: auth,
          builder: (context, _) => PinPad(
            title: confirming ? 'Ripeti il PIN' : 'Crea un PIN',
            message:
                _error ??
                (confirming
                    ? 'Serve a evitare errori di battitura.'
                    : 'Da 4 a 6 cifre. Ti servirà per aprire l\'app.'),
            isError: _error != null,
            isBusy: auth.isBusy,
            onSubmit: _submit,
          ),
        ),
      ),
    );
  }
}

/// Subito dopo il PIN: proposta di usare impronta o volto al suo posto.
class BiometricOfferScreen extends StatefulWidget {
  const BiometricOfferScreen({super.key});

  @override
  State<BiometricOfferScreen> createState() => _BiometricOfferScreenState();
}

class _BiometricOfferScreenState extends State<BiometricOfferScreen> {
  bool _failed = false;

  Future<void> _enable() async {
    final auth = AppScope.of(context).auth;
    if (await auth.enableBiometrics()) {
      auth.finishSetup();
    } else if (mounted) {
      setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        Icon(
                          Icons.fingerprint_rounded,
                          size: 96,
                          color: c.primary,
                        ),
                        const SizedBox(height: 24),
                        Text(
                          'Accedi senza digitare il PIN',
                          textAlign: TextAlign.center,
                          style: context.text.headlineMedium,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _failed
                              ? 'Biometria non attivata. Riprova, oppure '
                                    'attivala più tardi dalle impostazioni.'
                              : "Usa l'impronta o il volto registrati su "
                                    'questo dispositivo. Il PIN resta valido.',
                          textAlign: TextAlign.center,
                          style: context.text.bodyLarge!.copyWith(
                            color: _failed ? c.error : c.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              FilledButton(
                onPressed: _enable,
                child: const Text('Attiva la biometria'),
              ),
              const SizedBox(height: 8),
              TextButton(
                style: TextButton.styleFrom(minimumSize: const Size(64, 56)),
                onPressed: AppScope.of(context).auth.finishSetup,
                child: const Text('Usa solo il PIN'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
