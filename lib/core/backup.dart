import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:pointycastle/export.dart';

import 'crypto.dart';

// Il file è un JSON con:
//  - key: la master key cifrata con il codice di recupero (salt|blob)
//  - data: il contenuto, cifrato con la master key
//  - mac: HMAC-SHA256 di data, per riconoscere un file rovinato o modificato

const _format = 'securevault-backup';
// 2: le password hanno una nota, che la versione 1 perderebbe in silenzio.
const _version = 2;

enum BackupProblem { notABackup, newerVersion, damaged }

class BackupException implements Exception {
  const BackupException(this.problem);

  final BackupProblem problem;

  String get message => switch (problem) {
    BackupProblem.notABackup => 'Questo file non è un backup di SecureVault.',
    BackupProblem.newerVersion =>
      "Backup creato con una versione più recente dell'app. Aggiornala e "
          'riprova.',
    BackupProblem.damaged => 'Il file di backup è danneggiato.',
  };
}

/// [recoveryKey] è la master key già cifrata con il codice di recupero.
Future<String> encodeBackup(
  Map<String, dynamic> content, {
  required String masterKey,
  required String recoveryKey,
}) => compute(_encode, (
  content: content,
  masterKey: masterKey,
  recoveryKey: recoveryKey,
));

/// Controlla che [file] sia un backup leggibile, senza decifrarlo.
void checkBackup(String file) => _parse(file);

/// Restituisce null se il codice di recupero è sbagliato.
Future<Map<String, dynamic>?> decodeBackup(String file, String code) =>
    compute(_decode, (file: file, code: normalizeRecoveryCode(code)));

String _encode(
  ({Map<String, dynamic> content, String masterKey, String recoveryKey}) a,
) {
  final data = encryptText(jsonEncode(a.content), a.masterKey);
  return jsonEncode({
    'format': _format,
    'version': _version,
    'key': a.recoveryKey,
    'data': data,
    'mac': _mac(data, a.masterKey),
  });
}

Map<String, dynamic>? _decode(({String file, String code}) a) {
  final (:salt, :blob, :data, :mac) = _parse(a.file);
  final masterKey = decryptMasterKey(blob, derivePinKey(a.code, salt));
  if (masterKey == null) return null;
  final content = _mac(data, masterKey) == mac
      ? decryptText(data, masterKey)
      : null;
  if (content == null) throw const BackupException(BackupProblem.damaged);
  return jsonDecode(content) as Map<String, dynamic>;
}

({String salt, String blob, String data, String mac}) _parse(String file) {
  final Object? json;
  try {
    json = jsonDecode(file);
  } on FormatException {
    throw const BackupException(BackupProblem.notABackup);
  }
  if (json is! Map || json['format'] != _format) {
    throw const BackupException(BackupProblem.notABackup);
  }
  final version = json['version'];
  if (version is int && version > _version) {
    throw const BackupException(BackupProblem.newerVersion);
  }
  if (json case {
    'key': final String key,
    'data': final String data,
    'mac': final String mac,
  }) {
    final parts = key.split('|');
    if (parts.length == 2 && RegExp(r'^([0-9a-f]{2})+$').hasMatch(parts[0])) {
      return (salt: parts[0], blob: parts[1], data: data, mac: mac);
    }
  }
  throw const BackupException(BackupProblem.damaged);
}

/// Usa una chiave derivata, per non riusare quella di cifratura.
String _mac(String data, String masterKey) {
  Uint8List hmac(Uint8List key, String text) => (HMac(
    SHA256Digest(),
    64,
  )..init(KeyParameter(key))).process(utf8.encode(text));
  return toHex(hmac(hmac(fromHex(masterKey), _format), data));
}
