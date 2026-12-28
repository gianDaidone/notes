import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../state/app_updater.dart';
import 'dialogs.dart';

/// Riga delle impostazioni che cerca e installa gli aggiornamenti.
class UpdateTile extends StatefulWidget {
  const UpdateTile({super.key});

  @override
  State<UpdateTile> createState() => _UpdateTileState();
}

class _UpdateTileState extends State<UpdateTile> {
  String? _version;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    AppUpdater.currentVersion().then((version) {
      if (mounted) setState(() => _version = version);
    });
  }

  Future<void> _update() async {
    setState(() => _checking = true);
    AppRelease? release;
    try {
      release = await AppUpdater.latest();
    } catch (_) {
      // Senza rete, o GitHub non risponde.
    }
    if (!mounted) return;
    setState(() => _checking = false);
    if (release == null) {
      return showSnack(
        context,
        'Aggiornamenti non controllati. Verifica la connessione.',
      );
    }
    if (!isNewerVersion(release.version, _version ?? '')) {
      return showSnack(context, "Hai già l'ultima versione");
    }
    final size = (release.size / 1000000).round();
    final go = await confirmAction(
      context,
      title: 'Versione ${release.version} disponibile',
      message:
          "L'app scarica $size MB e poi Android ti chiede di confermare. "
          'Password e note restano al loro posto.',
      action: 'Aggiorna',
    );
    if (!go) return;
    if (!await AppUpdater.canInstall()) {
      if (!mounted) return;
      final open = await confirmAction(
        context,
        title: 'Serve un permesso',
        message:
            'Consenti a SecureVault di installare app, poi torna qui e tocca '
            'di nuovo "Aggiorna app". Va fatto una volta sola.',
        action: 'Apri impostazioni',
      );
      if (open) await AppUpdater.openInstallSettings();
      return;
    }
    String? message;
    try {
      if (!await AppUpdater.install(release)) message = 'App non aggiornata';
    } on PlatformException catch (e) {
      message = e.code == 'network'
          ? 'Download non riuscito. Riprova.'
          : 'Aggiornamento non riuscito. Riprova.';
    }
    if (message != null && mounted) showSnack(context, message);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: AppUpdater.progress,
    builder: (context, progress, _) => ListTile(
      leading: const Icon(Icons.system_update_rounded),
      title: const Text('Aggiorna app'),
      subtitle: Text(
        progress != null
            ? progress < 100
                  ? 'Scarico… $progress%'
                  : 'Conferma per installare'
            : _checking
            ? 'Cerco aggiornamenti…'
            : 'Versione ${_version ?? 'sconosciuta'}',
      ),
      onTap: _version == null || _checking || progress != null ? null : _update,
    ),
  );
}
