import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../state/app_scope.dart';
import '../widgets/dialogs.dart';
import '../widgets/group.dart';
import '../widgets/update_tile.dart';
import 'backup_actions.dart';
import 'change_pin_screen.dart';
import 'recovery_code_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen>
    with WidgetsBindingObserver {
  late final _scope = AppScope.of(context);
  late final _auth = _scope.auth;
  bool _available = false;
  bool _changing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkBiometrics();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // L'utente può registrare un'impronta nelle impostazioni e poi tornare qui.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkBiometrics();
  }

  Future<void> _checkBiometrics() async {
    final available = await _auth.biometricsAvailable();
    if (mounted) setState(() => _available = available);
  }

  Future<void> _toggleBiometrics(bool enable) async {
    setState(() => _changing = true);
    if (enable) {
      final ok = await _auth.enableBiometrics();
      if (!ok && mounted) showSnack(context, 'Biometria non attivata');
    } else {
      await _auth.disableBiometrics();
    }
    if (mounted) setState(() => _changing = false);
  }

  Future<void> _newRecoveryCode() async {
    final saved = await Navigator.push(
      context,
      MaterialPageRoute<bool>(builder: (_) => const NewRecoveryCodeScreen()),
    );
    if ((saved ?? false) && mounted) {
      showSnack(context, 'Codice di recupero attivo');
    }
  }

  Future<void> _changePin() async {
    final changed = await Navigator.push(
      context,
      MaterialPageRoute<bool>(builder: (_) => const ChangePinScreen()),
    );
    if ((changed ?? false) && mounted) showSnack(context, 'PIN cambiato');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Impostazioni')),
    body: ListView(
      // In fondo resta spazio per scorrere le righe sopra un avviso.
      padding: const EdgeInsets.all(pagePadding).copyWith(bottom: 96),
      children: [
        const GroupTitle('Tema'),
        ValueListenableBuilder(
          valueListenable: _scope.theme,
          builder: (context, mode, _) => Group(
            children: [
              _themeOption(ThemeMode.system, 'Come il dispositivo', mode),
              _themeOption(ThemeMode.light, 'Chiaro', mode),
              _themeOption(ThemeMode.dark, 'Scuro', mode),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const GroupTitle('Accesso'),
        ListenableBuilder(
          listenable: _auth,
          builder: (context, _) => Group(
            children: [
              SwitchListTile(
                secondary: const Icon(Icons.fingerprint_rounded),
                title: const Text('Sblocco biometrico'),
                subtitle: Text(
                  _available
                      ? 'Impronta o volto al posto del PIN'
                      : "Registra prima un'impronta o il volto nelle "
                            'impostazioni del dispositivo',
                ),
                value: _auth.biometricsEnabled,
                onChanged:
                    _changing || (!_available && !_auth.biometricsEnabled)
                    ? null
                    : _toggleBiometrics,
              ),
              ListTile(
                leading: const Icon(Icons.dialpad_rounded),
                title: const Text('Cambia PIN'),
                onTap: _changePin,
              ),
              ListTile(
                leading: const Icon(Icons.key_rounded),
                title: const Text('Codice di recupero'),
                subtitle: Text(
                  _auth.hasRecoveryCode
                      ? 'Attivo. Toccando qui ne crei uno nuovo'
                      : 'Da creare: serve se dimentichi il PIN',
                ),
                onTap: _newRecoveryCode,
              ),
              ListTile(
                leading: const Icon(Icons.lock_outline_rounded),
                title: const Text('Blocca ora'),
                onTap: () => _auth.lock(byUser: true),
              ),
            ],
          ),
        ),
        if (backupSupported) ...[
          const SizedBox(height: 16),
          const GroupTitle('Backup'),
          Group(
            children: [
              ListTile(
                leading: const Icon(Icons.save_alt_rounded),
                title: const Text('Crea un backup'),
                subtitle: const Text('Un file cifrato, senza internet'),
                onTap: () => createBackup(context),
              ),
              ListTile(
                leading: const Icon(Icons.settings_backup_restore_rounded),
                title: const Text('Ripristina un backup'),
                onTap: () => restoreBackup(context),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const GroupTitle('App'),
          const Group(children: [UpdateTile()]),
        ],
      ],
    ),
  );

  Widget _themeOption(ThemeMode mode, String label, ThemeMode current) {
    final active = mode == current;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: active,
      child: ListTile(
        leading: Icon(switch (mode) {
          ThemeMode.system => Icons.brightness_auto_outlined,
          ThemeMode.light => Icons.light_mode_outlined,
          ThemeMode.dark => Icons.dark_mode_outlined,
        }),
        title: Text(label),
        trailing: active
            ? Icon(Icons.check_rounded, color: context.colors.primary)
            : null,
        onTap: () => _scope.theme.select(mode),
      ),
    );
  }
}
