import 'package:flutter/widgets.dart';

import '../data/key_value_store.dart';
import '../data/vault_repository.dart';
import 'auth_controller.dart';
import 'theme_controller.dart';

/// Rende i servizi dell'app raggiungibili da ogni schermata.
class AppScope extends InheritedWidget {
  const AppScope({
    super.key,
    required this.store,
    required this.auth,
    required this.vault,
    required this.theme,
    required super.child,
  });

  final KeyValueStore store;
  final AuthController auth;
  final VaultRepository vault;
  final ThemeController theme;

  static AppScope of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!;

  @override
  bool updateShouldNotify(AppScope oldWidget) => false;
}
