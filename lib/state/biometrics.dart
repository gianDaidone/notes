import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

import '../core/constants.dart';

/// La biometria è cambiata (per esempio una nuova impronta): serve il PIN e
/// lo sblocco va riattivato.
class BiometricsInvalidated implements Exception {
  const BiometricsInvalidated();
}

/// Copia della master key accessibile solo con impronta o volto. A proteggerla
/// è il sistema operativo, non un semplice controllo nell'app.
abstract interface class Biometrics {
  factory Biometrics.platform() =>
      Platform.isAndroid ? _AndroidBiometrics() : _AppleBiometrics();

  /// Il dispositivo ha il sensore e almeno un'impronta o un volto registrati.
  Future<bool> isAvailable();

  Future<bool> isEnabled();

  /// Chiede il riconoscimento e salva la chiave; false se annullato o fallito.
  Future<bool> save(String masterKey);

  /// Chiede il riconoscimento; null se annullato o fallito.
  Future<String?> read();

  Future<void> clear();
}

/// Vedi BiometricVault.kt.
class _AndroidBiometrics implements Biometrics {
  static const _channel = MethodChannel('securevault/biometrics');

  @override
  Future<bool> isAvailable() async =>
      await _channel.invokeMethod<bool>('isAvailable') ?? false;

  @override
  Future<bool> isEnabled() async =>
      await _channel.invokeMethod<bool>('isEnabled') ?? false;

  @override
  Future<bool> save(String masterKey) async {
    try {
      await _channel.invokeMethod<void>('save', masterKey);
      return true;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<String?> read() async {
    try {
      return await _channel.invokeMethod<String>('read');
    } on PlatformException catch (e) {
      if (e.code == 'invalidated') throw const BiometricsInvalidated();
      return null;
    }
  }

  @override
  Future<void> clear() => _channel.invokeMethod<void>('clear');
}

/// Portachiavi con accesso limitato alla biometria registrata al momento.
class _AppleBiometrics implements Biometrics {
  static const _protected = FlutterSecureStorage(
    iOptions: IOSOptions(
      accountName: 'securevault_biometric',
      accessibility: KeychainAccessibility.passcode,
      accessControlFlags: [AccessControlFlag.biometryCurrentSet],
    ),
  );
  static const _plain = FlutterSecureStorage();

  @override
  Future<bool> isAvailable() async {
    final auth = LocalAuthentication();
    return await auth.canCheckBiometrics &&
        (await auth.getAvailableBiometrics()).isNotEmpty;
  }

  @override
  Future<bool> isEnabled() async =>
      await _plain.read(key: StoreKeys.biometricEnabled) == 'true';

  @override
  Future<bool> save(String masterKey) async {
    try {
      final ok = await LocalAuthentication().authenticate(
        localizedReason: 'Attiva lo sblocco biometrico',
        biometricOnly: true,
      );
      if (!ok) return false;
      await _protected.write(
        key: StoreKeys.biometricMasterKey,
        value: masterKey,
      );
      await _plain.write(key: StoreKeys.biometricEnabled, value: 'true');
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<String?> read() async {
    final String? key;
    try {
      key = await _protected.read(key: StoreKeys.biometricMasterKey);
    } on PlatformException {
      return null; // annullato
    }
    if (key == null) {
      await clear();
      throw const BiometricsInvalidated();
    }
    return key;
  }

  @override
  Future<void> clear() async {
    await _plain.delete(key: StoreKeys.biometricEnabled);
    await _protected.delete(key: StoreKeys.biometricMasterKey);
  }
}
