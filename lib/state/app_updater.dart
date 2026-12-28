import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const _repository = 'gianDaidone/notes';

typedef AppRelease = ({String version, String url, String sha256, int size});

/// Cerca e installa le versioni pubblicate su GitHub. È l'unico punto dell'app
/// che usa internet, e solo quando lo chiede l'utente (vedi AppUpdater.kt).
abstract final class AppUpdater {
  static const _channel = MethodChannel('securevault/updater');

  /// Percentuale scaricata; null se non c'è un aggiornamento in corso.
  static final progress = ValueNotifier<int?>(null);

  static Future<String?> currentVersion() async {
    try {
      return await _channel.invokeMethod<String>('version');
    } on MissingPluginException {
      return null;
    }
  }

  /// Ultima versione pubblicata.
  static Future<AppRelease> latest() async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15)
      ..userAgent = 'SecureVault';
    try {
      final request = await client.getUrl(
        Uri.https('api.github.com', '/repos/$_repository/releases/latest'),
      );
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException('HTTP ${response.statusCode}');
      }
      final body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 15));
      return parseRelease(jsonDecode(body) as Map<String, dynamic>);
    } finally {
      client.close(force: true);
    }
  }

  static Future<bool> canInstall() async =>
      await _channel.invokeMethod<bool>('canInstall') ?? false;

  static Future<void> openInstallSettings() =>
      _channel.invokeMethod<void>('openInstallSettings');

  /// False se l'utente annulla. Se riesce, Android chiude e sostituisce l'app.
  static Future<bool> install(AppRelease release) async {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'progress') progress.value = call.arguments as int;
    });
    progress.value = 0;
    try {
      return await _channel.invokeMethod<bool>('install', {
            'url': release.url,
            'sha256': release.sha256,
            'size': release.size,
          }) ??
          false;
    } finally {
      progress.value = null;
    }
  }
}

/// Legge la risposta di GitHub. Lancia [FormatException] se manca un APK con
/// la sua impronta SHA-256 o se l'indirizzo non è quello della repository.
@visibleForTesting
AppRelease parseRelease(Map<String, dynamic> json) {
  final tag = json['tag_name'];
  final assets = json['assets'];
  if (tag is String && assets is List) {
    for (final asset in assets) {
      if (asset
          case {
            'name': final String name,
            'browser_download_url': final String url,
            'digest': final String digest,
            'size': final int size,
          }
          when name.endsWith('.apk') &&
              url.startsWith('https://github.com/$_repository/releases/') &&
              RegExp(r'^sha256:[0-9a-f]{64}$').hasMatch(digest) &&
              size > 0) {
        return (
          version: tag.replaceFirst(RegExp('^v'), ''),
          url: url,
          sha256: digest.substring(7),
          size: size,
        );
      }
    }
  }
  throw const FormatException('Release senza APK verificabile');
}

/// Confronta versioni come 1.4.0 e 1.10.0, numero per numero.
bool isNewerVersion(String candidate, String current) {
  List<int> parts(String v) => [
    for (final part in v.split('.')) int.tryParse(part) ?? 0,
  ];
  final a = parts(candidate);
  final b = parts(current);
  for (var i = 0; i < a.length || i < b.length; i++) {
    final diff = (i < a.length ? a[i] : 0) - (i < b.length ? b[i] : 0);
    if (diff != 0) return diff > 0;
  }
  return false;
}
