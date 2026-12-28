import 'package:flutter/material.dart';

import '../core/constants.dart';
import '../data/key_value_store.dart';

class ThemeController extends ValueNotifier<ThemeMode> {
  ThemeController(this._store) : super(ThemeMode.system);

  final KeyValueStore _store;

  Future<void> load() async {
    try {
      final saved = await _store.read(StoreKeys.theme);
      value = ThemeMode.values.asNameMap()[saved] ?? ThemeMode.system;
    } catch (_) {
      // Preferenza non leggibile: resta il tema di sistema.
    }
  }

  Future<void> select(ThemeMode mode) async {
    value = mode;
    await _store.write(StoreKeys.theme, mode.name);
  }
}
