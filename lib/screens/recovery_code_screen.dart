import 'package:flutter/material.dart';

import '../core/crypto.dart';
import '../core/theme.dart';
import '../state/app_scope.dart';
import '../state/secret_clipboard.dart';
import '../widgets/dialogs.dart';
import '../widgets/group.dart';
import '../widgets/pin_pad.dart';

/// Mostra un nuovo codice di recupero, che diventa valido solo quando l'utente
/// conferma di averlo salvato.
class RecoveryCodeScreen extends StatefulWidget {
  const RecoveryCodeScreen({super.key, required this.onSaved});

  final VoidCallback onSaved;

  @override
  State<RecoveryCodeScreen> createState() => _RecoveryCodeScreenState();
}

class _RecoveryCodeScreenState extends State<RecoveryCodeScreen> {
  final _code = generateRecoveryCode();
  bool _saving = false;

  Future<void> _copy() async {
    await copySecret(recoveryCodeGroups(_code).join('-'));
    if (mounted) {
      showSnack(context, 'Codice copiato. Sparirà dagli appunti tra 30 s.');
    }
  }

  Future<void> _confirm() async {
    setState(() => _saving = true);
    try {
      await AppScope.of(context).auth.saveRecoveryCode(_code);
      if (mounted) widget.onSaved();
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      showSnack(context, 'Codice non attivato. Riprova.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final groups = recoveryCodeGroups(_code);
    final codeStyle = context.text.headlineSmall!.copyWith(
      letterSpacing: 2,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Scaffold(
      // Qui, e non nel corpo, perché gli avvisi compaiano sopra il pulsante.
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.all(24),
        child: FilledButton(
          onPressed: _saving ? null : _confirm,
          child: const Text('Ho salvato il codice'),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Salva il codice di recupero',
                          textAlign: TextAlign.center,
                          style: context.text.headlineMedium,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Se dimentichi il PIN, con questo codice ne crei uno '
                          'nuovo senza perdere i dati. Scrivilo su carta o '
                          'tienilo fuori da questo telefono: non potrai '
                          'rivederlo.',
                          textAlign: TextAlign.center,
                          style: context.text.bodyLarge!.copyWith(
                            color: context.colors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 32),
                        Segment(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 24),
                            child: Semantics(
                              label: groups
                                  .map((g) => g.split('').join(' '))
                                  .join(', '),
                              excludeSemantics: true,
                              child: Column(
                                spacing: 12,
                                children: [
                                  for (var i = 0; i < groups.length; i += 2)
                                    Row(
                                      children: [
                                        for (final g in groups.skip(i).take(2))
                                          Expanded(
                                            child: Text(
                                              g,
                                              textAlign: TextAlign.center,
                                              style: codeStyle,
                                            ),
                                          ),
                                      ],
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextButton.icon(
                          onPressed: _copy,
                          icon: const Icon(Icons.content_copy_rounded),
                          label: const Text('Copia codice'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Dalle impostazioni: chiede il PIN e poi mostra un nuovo codice. Restituisce
/// true se è stato attivato.
class NewRecoveryCodeScreen extends StatefulWidget {
  const NewRecoveryCodeScreen({super.key});

  @override
  State<NewRecoveryCodeScreen> createState() => _NewRecoveryCodeScreenState();
}

class _NewRecoveryCodeScreenState extends State<NewRecoveryCodeScreen> {
  late final _auth = AppScope.of(context).auth;
  bool _verified = false;
  String? _error;

  Future<void> _submit(String pin) async {
    final ok = await _auth.verifyPin(pin);
    if (!mounted) return;
    setState(() {
      _verified = ok;
      _error = ok ? null : 'PIN errato. Riprova.';
    });
  }

  @override
  Widget build(BuildContext context) => _verified
      ? RecoveryCodeScreen(onSaved: () => Navigator.pop(context, true))
      : Scaffold(
          appBar: AppBar(),
          body: SafeArea(
            top: false,
            child: ListenableBuilder(
              listenable: _auth,
              builder: (context, _) => PinPad(
                title: 'Inserisci il PIN',
                message:
                    _error ??
                    (_auth.hasRecoveryCode
                        ? 'Il nuovo codice sostituirà quello attuale. I backup '
                              'già fatti si apriranno ancora con il vecchio.'
                        : null),
                isError: _error != null,
                isBusy: _auth.isBusy,
                onSubmit: _submit,
              ),
            ),
          ),
        );
}
