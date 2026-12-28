import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/backup.dart';
import '../core/crypto.dart';
import '../core/theme.dart';
import '../state/app_scope.dart';
import '../state/backup_files.dart';
import '../widgets/dialogs.dart';
import '../widgets/recovery_code_field.dart';
import 'recovery_code_screen.dart';

/// Il selettore di file è implementato solo per Android.
bool get backupSupported => defaultTargetPlatform == TargetPlatform.android;

Future<void> createBackup(BuildContext context) async {
  final AppScope(:auth, :vault) = AppScope.of(context);
  if (!auth.hasRecoveryCode) {
    final go = await _confirm(
      context,
      title: 'Prima serve il codice',
      message:
          'Il backup si apre con il codice di recupero, che non hai ancora '
          'creato.',
      action: 'Crea codice',
    );
    if (!go || !context.mounted) return;
    final saved = await Navigator.push(
      context,
      MaterialPageRoute<bool>(builder: (_) => const NewRecoveryCodeScreen()),
    );
    if (!(saved ?? false) || !context.mounted) return;
  }
  final go = await _confirm(
    context,
    title: 'Crea un backup',
    message:
        'Il file è cifrato e si apre solo con il codice di recupero attivo '
        'adesso. Se non lo trovi più, creane prima uno nuovo.\n\n'
        'Tieni il file anche fuori da questo telefono, per esempio su una '
        'chiavetta o sul computer.',
    action: 'Scegli dove salvarlo',
  );
  if (!go) return;

  String message;
  try {
    final date = clock.now().toIso8601String().substring(0, 10);
    final file = await encodeBackup(
      await vault.exportContent(),
      masterKey: auth.masterKey!,
      recoveryKey: (await auth.wrappedRecoveryKey())!,
    );
    if (!await BackupFiles.save('SecureVault $date.backup', file)) return;
    message = 'Backup salvato';
  } on PlatformException {
    message = 'Backup non salvato. Prova in un altro punto.';
  } catch (_) {
    message = 'Backup non salvato. Riprova.';
  }
  if (context.mounted) showSnack(context, message);
}

Future<void> restoreBackup(BuildContext context) async {
  final String file;
  try {
    final picked = await BackupFiles.open();
    if (picked == null) return;
    checkBackup(picked);
    file = picked;
  } catch (e) {
    if (context.mounted) {
      showSnack(
        context,
        e is BackupException ? e.message : 'Il file non si può leggere.',
      );
    }
    return;
  }
  // Nel frattempo l'app può essersi bloccata.
  if (!context.mounted || AppScope.of(context).auth.masterKey == null) return;
  await Navigator.push(
    context,
    MaterialPageRoute<void>(builder: (_) => RestoreScreen(file: file)),
  );
}

Future<bool> _confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annulla'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

/// Chiede il codice e aggiunge all'archivio il contenuto di [file].
class RestoreScreen extends StatefulWidget {
  const RestoreScreen({super.key, required this.file});

  final String file;

  @override
  State<RestoreScreen> createState() => _RestoreScreenState();
}

class _RestoreScreenState extends State<RestoreScreen> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _restore() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    final vault = AppScope.of(context).vault;
    String error;
    try {
      final content = await decodeBackup(widget.file, _code.text);
      if (content != null) {
        final added = await vault.importContent(content);
        if (!mounted) return;
        final (:passwords, :notes) = added;
        showSnack(
          context,
          passwords + notes == 0
              ? 'Era già tutto presente'
              : 'Ripristinati: ${[if (passwords > 0) '$passwords password', if (notes > 0) '$notes ${notes == 1 ? 'nota' : 'note'}'].join(', ')}',
        );
        return Navigator.pop(context);
      }
      error = 'Codice errato. Serve quello attivo quando hai creato il backup.';
    } on BackupException catch (e) {
      error = e.message;
    } catch (_) {
      error = 'Ripristino non riuscito. I tuoi dati non sono cambiati.';
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      appBar: AppBar(title: const Text('Ripristina backup')),
      body: ListView(
        padding: const EdgeInsets.all(pagePadding),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
            child: Text(
              'Inserisci il codice di recupero che era attivo quando hai '
              'creato il backup. Password e note si aggiungono a quelle '
              'presenti: niente viene cancellato o sovrascritto.',
              style: context.text.bodyLarge!.copyWith(
                color: c.onSurfaceVariant,
              ),
            ),
          ),
          RecoveryCodeField(controller: _code),
          const SizedBox(height: 16),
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
          ValueListenableBuilder(
            valueListenable: _code,
            builder: (context, value, _) => FilledButton(
              onPressed:
                  _busy ||
                      normalizeRecoveryCode(value.text).length !=
                          recoveryCodeLength
                  ? null
                  : _restore,
              child: Text(_busy ? 'Ripristino in corso…' : 'Ripristina'),
            ),
          ),
        ],
      ),
    );
  }
}
