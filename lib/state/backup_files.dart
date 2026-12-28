import 'package:flutter/services.dart';

/// Salva e apre i backup con il selettore di file di sistema, limitato alle
/// memorie locali (vedi BackupFiles.kt).
abstract final class BackupFiles {
  static const _channel = MethodChannel('securevault/backup');

  /// Il selettore è aperto: l'app non è visibile, ma l'utente la sta usando.
  static bool get isPicking => _isPicking;
  static bool _isPicking = false;

  /// False se l'utente annulla.
  static Future<bool> save(String name, String text) async =>
      await _pick<bool>('save', {'name': name, 'text': text}) ?? false;

  /// Null se l'utente annulla.
  static Future<String?> open() => _pick<String>('open');

  static Future<T?> _pick<T>(String method, [Object? arguments]) async {
    _isPicking = true;
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } finally {
      _isPicking = false;
    }
  }
}
