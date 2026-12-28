import 'package:securevault/data/key_value_store.dart';
import 'package:securevault/state/biometrics.dart';

class MemoryStore implements KeyValueStore {
  final data = <String, String>{};

  @override
  Future<String?> read(String key) async => data[key];

  @override
  Future<void> write(String key, String value) async => data[key] = value;
}

class FakeBiometrics implements Biometrics {
  FakeBiometrics({this.available = false});

  bool available;

  /// Il prossimo riconoscimento riesce.
  bool succeeds = true;
  bool invalidated = false;
  int reads = 0;
  String? _key;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<bool> isEnabled() async => _key != null;

  @override
  Future<bool> save(String masterKey) async {
    if (succeeds) _key = masterKey;
    return succeeds;
  }

  @override
  Future<String?> read() async {
    reads++;
    if (invalidated) {
      _key = null;
      throw const BiometricsInvalidated();
    }
    return succeeds ? _key : null;
  }

  @override
  Future<void> clear() async => _key = null;
}
