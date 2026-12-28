import 'package:flutter_test/flutter_test.dart';
import 'package:securevault/core/crypto.dart';
import 'package:securevault/core/validators.dart';

void main() {
  // Valori generati con crypto-es, la libreria dell'app React Native.
  const salt = '00112233445566778899aabbccddeeff';
  const derived =
      'e416ecbce048139b185d453f5cfae6a56f591c94f9df3d440e6f30a206cf633a';
  final masterKey = '0f' * 32;

  test('compatibile con i dati prodotti da crypto-es', () {
    expect(derivePinKey('1234', salt), derived);
    expect(
      hashPin('1234', salt),
      '6a77a1d6721cae5eb5ef4220bae33992b47b69e84d668cff043999210d41f4fb'
      '01bfdde7c6c2d6b4c3ca7b6554a7b2454bbbf82c813adfc1acc905ea0908de5d',
    );
    expect(
      decryptMasterKey(
        'a0a1a2a3a4a5a6a7a8a9aaabacadaeaf:63f9a75d3b698806b25bd9d1dbc8698a'
        'c08d9245b5b47ee81fd63e9815f269b5c90276fd83c6ea7dd6ff4d6eda47de2b',
        derived,
      ),
      masterKey,
    );
    expect(
      decryptText(
        'oKGio6SlpqeoqaqrrK2urw==:KbpXRcqJavHtUmmgZ/hk4w==',
        masterKey,
      ),
      'Pàsswörd🔑!',
    );
  });

  test('cifra con IV casuale e decifra', () {
    final a = encryptText('segreto', masterKey);
    expect(a, isNot(encryptText('segreto', masterKey)));
    expect(decryptText(a, masterKey), 'segreto');
    expect(
      decryptMasterKey(encryptMasterKey(masterKey, derived), derived),
      masterKey,
    );
  });

  test('dati corrotti o chiave errata non lanciano eccezioni', () {
    for (final blob in ['', 'x', 'a:b', 'AAAA:AAAA', '::']) {
      expect(decryptText(blob, masterKey), isNull);
      expect(decryptMasterKey(blob, derived), isNull);
    }
    final blob = encryptText('segreto', masterKey);
    for (var i = 0; i < 50; i++) {
      expect(decryptText(blob, generateMasterKey()), isNot('segreto'));
    }
  });

  test('generatori', () {
    expect(
      generateId(),
      matches(
        RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-'
          r'[0-9a-f]{12}$',
        ),
      ),
    );
  });

  test('validazione PIN', () {
    expect(validatePin('123'), isNotNull);
    expect(validatePin('1234567'), isNotNull);
    expect(validatePin('12a4'), isNotNull);
    expect(validatePin('1234'), isNull);
    expect(validatePin('123456'), isNull);
  });
}
