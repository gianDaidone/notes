import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

import 'constants.dart';

// Formati identici all'app React Native (crypto-es):
//  - master key cifrata: ivHex:ciphertextHex
//  - password e note cifrate: ivBase64:ciphertextBase64

final _random = Random.secure();

Uint8List randomBytes(int length) =>
    Uint8List.fromList(List.generate(length, (_) => _random.nextInt(256)));

String toHex(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

Uint8List fromHex(String hex) {
  if (hex.length.isOdd) throw const FormatException('Hex non valido');
  return Uint8List.fromList([
    for (var i = 0; i < hex.length; i += 2)
      int.parse(hex.substring(i, i + 2), radix: 16),
  ]);
}

String generateSalt() => toHex(randomBytes(saltLengthBytes));

String generateMasterKey() => toHex(randomBytes(keyLengthBytes));

/// UUID v4.
String generateId() {
  final b = randomBytes(16);
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = toHex(b);
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
      '${h.substring(16, 20)}-${h.substring(20)}';
}

// Senza I, L, O e U, che si confondono con altri caratteri.
const _codeAlphabet = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
const recoveryCodeLength = 24; // 120 bit

String generateRecoveryCode() => List.generate(
  recoveryCodeLength,
  (_) => _codeAlphabet[_random.nextInt(_codeAlphabet.length)],
).join();

/// Toglie spazi e trattini e corregge i caratteri letti male.
String normalizeRecoveryCode(String input) => input
    .toUpperCase()
    .replaceAll(RegExp('[^0-9A-Z]'), '')
    .replaceAll('O', '0')
    .replaceAll(RegExp('[IL]'), '1');

/// Gruppi da quattro caratteri, più facili da trascrivere.
List<String> recoveryCodeGroups(String code) => [
  for (var i = 0; i < code.length; i += 4) code.substring(i, i + 4),
];

/// PBKDF2-HMAC-SHA256, chiave da 256 bit in hex.
String derivePinKey(String pin, String saltHex) {
  final derivator = PBKDF2KeyDerivator(
    HMac(SHA256Digest(), 64),
  )..init(Pbkdf2Parameters(fromHex(saltHex), pbkdf2Iterations, keyLengthBytes));
  return toHex(derivator.process(utf8.encode(pin)));
}

/// SHA-512(pin + salt), usato solo per verificare il PIN.
String hashPin(String pin, String saltHex) =>
    toHex(SHA512Digest().process(utf8.encode(pin + saltHex)));

Uint8List _aesCbc(bool encrypt, Uint8List data, Uint8List key, Uint8List iv) {
  final cipher = PaddedBlockCipherImpl(
    PKCS7Padding(),
    CBCBlockCipher(AESEngine()),
  );
  if (encrypt && data.isEmpty) {
    // PaddedBlockCipherImpl non accetta un testo vuoto: il risultato è un
    // blocco di solo padding.
    final cbc = CBCBlockCipher(AESEngine())
      ..init(true, ParametersWithIV(KeyParameter(key), iv));
    return cbc.process(Uint8List(16)..fillRange(0, 16, 16));
  }
  cipher.init(
    encrypt,
    PaddedBlockCipherParameters(ParametersWithIV(KeyParameter(key), iv), null),
  );
  return cipher.process(data);
}

String encryptMasterKey(String masterKeyHex, String derivedKeyHex) {
  final iv = randomBytes(ivLengthBytes);
  final out = _aesCbc(true, fromHex(masterKeyHex), fromHex(derivedKeyHex), iv);
  return '${toHex(iv)}:${toHex(out)}';
}

/// Restituisce null se la chiave è sbagliata o i dati sono corrotti.
String? decryptMasterKey(String blob, String derivedKeyHex) {
  final out = _tryDecrypt(blob, derivedKeyHex, fromHex);
  return out == null || out.length != keyLengthBytes ? null : toHex(out);
}

String encryptText(String plaintext, String masterKeyHex) {
  final iv = randomBytes(ivLengthBytes);
  final out = _aesCbc(true, utf8.encode(plaintext), fromHex(masterKeyHex), iv);
  return '${base64.encode(iv)}:${base64.encode(out)}';
}

/// Restituisce null se la chiave è sbagliata o i dati sono corrotti.
String? decryptText(String blob, String masterKeyHex) {
  final out = _tryDecrypt(blob, masterKeyHex, base64.decode);
  if (out == null) return null;
  try {
    return utf8.decode(out);
  } on FormatException {
    return null;
  }
}

Uint8List? _tryDecrypt(
  String blob,
  String keyHex,
  Uint8List Function(String) decode,
) {
  final parts = blob.split(':');
  if (parts.length != 2) return null;
  try {
    return _aesCbc(false, decode(parts[1]), fromHex(keyHex), decode(parts[0]));
  } on FormatException {
    return null;
  } on ArgumentError {
    return null; // padding o lunghezza non validi
  } on StateError {
    return null;
  }
}
