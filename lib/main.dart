import 'package:flutter/material.dart';

import 'app.dart';
import 'data/key_value_store.dart';
import 'data/vault_repository.dart';
import 'state/app_scope.dart';
import 'state/auth_controller.dart';
import 'state/biometrics.dart';
import 'state/theme_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const store = SecureKeyValueStore();
  final auth = AuthController(store, Biometrics.platform());
  final theme = ThemeController(store);
  await theme.load();
  runApp(
    AppScope(
      store: store,
      auth: auth,
      vault: VaultRepository(masterKey: () => auth.masterKey),
      theme: theme,
      child: const SecureVaultApp(),
    ),
  );
}
