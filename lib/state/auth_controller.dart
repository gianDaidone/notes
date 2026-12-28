import 'package:flutter/foundation.dart';

import '../core/constants.dart';
import '../core/crypto.dart';
import '../data/key_value_store.dart';
import 'biometrics.dart';
import 'lockout_controller.dart';

enum AuthStatus {
  loading,
  firstLaunch,

  /// PIN appena creato: si mostra il codice di recupero.
  showRecoveryCode,

  /// Poi si propone lo sblocco biometrico.
  offerBiometrics,
  locked,
  unlocked,
  storageError,
}

/// Gestisce PIN, biometria e master key, tenuta solo in memoria.
class AuthController extends ChangeNotifier {
  AuthController(this._store, this._biometrics);

  final KeyValueStore _store;
  final Biometrics _biometrics;

  AuthStatus _status = AuthStatus.loading;
  bool _isBusy = false;
  bool _biometricsEnabled = false;
  bool _askBiometricsOnLock = true;
  bool _hasRecoveryCode = false;
  String? _masterKey;

  /// Chiave ottenuta con il recupero, in attesa del nuovo PIN.
  String? _recoveredKey;

  AuthStatus get status => _status;
  bool get isBusy => _isBusy;
  String? get masterKey => _masterKey;
  bool get biometricsEnabled => _biometricsEnabled;
  bool get hasRecoveryCode => _hasRecoveryCode;

  /// C'è una chiave in memoria da proteggere con il blocco automatico. Durante
  /// la prima configurazione l'archivio è vuoto, e bloccare farebbe perdere il
  /// codice a chi è uscito dall'app per salvarlo.
  bool get shouldAutoLock =>
      _recoveredKey != null || _status == AuthStatus.unlocked;

  /// False dopo un blocco voluto dall'utente: riaprire subito la richiesta
  /// dell'impronta vanificherebbe il blocco.
  bool get askBiometricsOnLock => _askBiometricsOnLock;

  Future<void> init() async {
    try {
      final hash = await _store.read(StoreKeys.pinHash);
      _status = hash == null ? AuthStatus.firstLaunch : AuthStatus.locked;
      _biometricsEnabled = hash != null && await _isEnabledAndAvailable();
      _hasRecoveryCode = await _store.read(StoreKeys.recovery) != null;
    } catch (_) {
      _status = AuthStatus.storageError;
    }
    notifyListeners();
  }

  Future<bool> _isEnabledAndAvailable() async {
    try {
      return await _biometrics.isEnabled() && await _biometrics.isAvailable();
    } catch (_) {
      return false; // resta il PIN
    }
  }

  Future<bool> biometricsAvailable() async {
    try {
      return await _biometrics.isAvailable();
    } catch (_) {
      return false;
    }
  }

  // ── PIN ───────────────────────────────────────────────────────────────────

  Future<void> setupPin(String pin) => _busy(() async {
    final masterKey = generateMasterKey();
    await _storePin(pin, masterKey);
    _masterKey = masterKey;
    _status = AuthStatus.showRecoveryCode;
  });

  /// Dopo il codice di recupero propone la biometria, se c'è.
  Future<void> continueSetup() async {
    final offer = await biometricsAvailable();
    if (_status != AuthStatus.showRecoveryCode) return;
    _status = offer ? AuthStatus.offerBiometrics : AuthStatus.unlocked;
    notifyListeners();
  }

  /// Conclude la prima configurazione, con o senza biometria.
  void finishSetup() {
    if (_status != AuthStatus.offerBiometrics) return;
    _status = AuthStatus.unlocked;
    notifyListeners();
  }

  Future<bool> unlock(String pin) => _busy(() async {
    final masterKey = await _masterKeyFor(pin);
    if (masterKey == null) return false;
    _open(masterKey);
    return true;
  });

  void _open(String masterKey) {
    _masterKey = masterKey;
    _status = AuthStatus.unlocked;
  }

  void lock({bool byUser = false}) {
    if (_masterKey == null && _recoveredKey == null) return;
    _masterKey = null;
    _recoveredKey = null;
    _askBiometricsOnLock = !byUser;
    _status = AuthStatus.locked;
    notifyListeners();
  }

  /// La master key non cambia: viene solo ricifrata con il nuovo PIN, quindi
  /// i dati salvati e lo sblocco biometrico restano validi.
  Future<bool> changePin(String oldPin, String newPin) => _busy(() async {
    final masterKey = await _masterKeyFor(oldPin);
    if (masterKey == null) return false;
    await _storePin(newPin, masterKey);
    return true;
  });

  Future<bool> verifyPin(String pin) =>
      _busy(() async => await _masterKeyFor(pin) != null);

  // ── Recupero ──────────────────────────────────────────────────────────────

  /// Rende valido [code], al posto dell'eventuale codice precedente. Il codice
  /// non viene salvato: serve solo a cifrare una copia della master key.
  Future<void> saveRecoveryCode(String code) => _busy(() async {
    final key = _masterKey ?? (throw StateError("L'app è bloccata."));
    final w = await compute(_wrap, (pin: code, masterKey: key));
    await _store.write(StoreKeys.recovery, '${w.salt}|${w.blob}');
    _hasRecoveryCode = true;
  });

  /// Master key cifrata con il codice di recupero, da mettere nei backup.
  Future<String?> wrappedRecoveryKey() => _store.read(StoreKeys.recovery);

  /// Se il codice è giusto si può scegliere un nuovo PIN con [resetPin].
  Future<bool> recoverWithCode(String code) => _busy(() async {
    final parts = (await _store.read(StoreKeys.recovery))?.split('|');
    if (parts == null || parts.length != 2) return false;
    _recoveredKey = await compute(_unwrapRecovery, (
      code: normalizeRecoveryCode(code),
      salt: parts[0],
      blob: parts[1],
    ));
    return _recoveredKey != null;
  });

  /// Come [recoverWithCode], ma con impronta o volto.
  Future<bool> recoverWithBiometrics() async {
    _recoveredKey = await _readBiometrics();
    return _recoveredKey != null;
  }

  /// False se il recupero è scaduto per il blocco automatico.
  Future<bool> resetPin(String newPin) => _busy(() async {
    final key = _recoveredKey;
    if (key == null) return false;
    await _storePin(newPin, key);
    await LockoutController.clearSaved(_store);
    _recoveredKey = null;
    _open(key);
    return true;
  });

  void cancelRecovery() => _recoveredKey = null;

  // ── Biometria ─────────────────────────────────────────────────────────────

  Future<bool> enableBiometrics() async {
    final key = _masterKey;
    if (key == null) return false;
    _biometricsEnabled = await _biometrics.save(key);
    notifyListeners();
    return _biometricsEnabled;
  }

  Future<void> disableBiometrics() async {
    await _biometrics.clear();
    _biometricsEnabled = false;
    notifyListeners();
  }

  /// False se annullato. Lancia [BiometricsInvalidated] se va riattivata.
  Future<bool> unlockWithBiometrics() async {
    final key = await _readBiometrics();
    if (key == null) return false;
    // Nel frattempo può essere stato inserito il PIN.
    if (_status == AuthStatus.locked) {
      _open(key);
      notifyListeners();
    }
    return true;
  }

  Future<String?> _readBiometrics() async {
    try {
      return await _biometrics.read();
    } on BiometricsInvalidated {
      _biometricsEnabled = false;
      notifyListeners();
      rethrow;
    }
  }

  // ── Interni ───────────────────────────────────────────────────────────────

  Future<String?> _masterKeyFor(String pin) async {
    final salt = await _store.read(StoreKeys.salt);
    final hash = await _store.read(StoreKeys.pinHash);
    final blob = await _store.read(StoreKeys.encryptedMasterKey);
    if (salt == null || hash == null || blob == null) return null;
    return compute(_unwrap, (pin: pin, salt: salt, hash: hash, blob: blob));
  }

  Future<void> _storePin(String pin, String masterKey) async {
    final w = await compute(_wrap, (pin: pin, masterKey: masterKey));
    await _store.write(StoreKeys.salt, w.salt);
    await _store.write(StoreKeys.encryptedMasterKey, w.blob);
    await _store.write(StoreKeys.pinHash, w.hash);
  }

  Future<T> _busy<T>(Future<T> Function() action) async {
    _isBusy = true;
    notifyListeners();
    try {
      return await action();
    } finally {
      _isBusy = false;
      notifyListeners();
    }
  }
}

// PBKDF2 gira in un isolate separato per non bloccare l'interfaccia.

String? _unwrap(({String pin, String salt, String hash, String blob}) a) {
  if (hashPin(a.pin, a.salt) != a.hash) return null;
  return decryptMasterKey(a.blob, derivePinKey(a.pin, a.salt));
}

String? _unwrapRecovery(({String code, String salt, String blob}) a) =>
    decryptMasterKey(a.blob, derivePinKey(a.code, a.salt));

({String salt, String blob, String hash}) _wrap(
  ({String pin, String masterKey}) a,
) {
  final salt = generateSalt();
  return (
    salt: salt,
    blob: encryptMasterKey(a.masterKey, derivePinKey(a.pin, salt)),
    hash: hashPin(a.pin, salt),
  );
}
