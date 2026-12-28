import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../core/constants.dart';
import '../data/key_value_store.dart';

/// Conta i tentativi errati e blocca l'inserimento per tempi crescenti.
/// Lo stato è salvato, quindi riavviare l'app non lo azzera.
class LockoutController extends ChangeNotifier {
  LockoutController(this._store);

  final KeyValueStore _store;

  int _failedAttempts = 0;
  DateTime? _until;
  Timer? _ticker;
  bool _disposed = false;

  int get failedAttempts => _failedAttempts;

  Duration get remaining {
    final left = _until?.difference(DateTime.now()) ?? Duration.zero;
    return left.isNegative ? Duration.zero : left;
  }

  bool get isLockedOut => remaining > Duration.zero;

  /// Azzera il conteggio salvato, per chi ha recuperato l'accesso.
  static Future<void> clearSaved(KeyValueStore store) => store.write(
    StoreKeys.lockoutState,
    jsonEncode({'failedAttempts': 0, 'lockoutUntil': null}),
  );

  Future<void> load() async {
    final raw = await _store.read(StoreKeys.lockoutState);
    if (raw != null) {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      _failedAttempts = json['failedAttempts'] as int;
      final until = json['lockoutUntil'] as int?;
      _until = until == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(until);
    }
    _update();
  }

  Future<void> recordFailedAttempt() async {
    _failedAttempts++;
    Duration? duration;
    for (final t in lockoutThresholds) {
      if (_failedAttempts >= t.attempts) duration = t.duration;
    }
    _until = duration == null ? null : DateTime.now().add(duration);
    _update();
    await _save();
  }

  Future<void> reset() async {
    _failedAttempts = 0;
    _until = null;
    _update();
    await _save();
  }

  Future<void> _save() => _store.write(
    StoreKeys.lockoutState,
    jsonEncode({
      'failedAttempts': _failedAttempts,
      'lockoutUntil': _until?.millisecondsSinceEpoch,
    }),
  );

  void _update() {
    if (_disposed) return;
    _ticker?.cancel();
    if (isLockedOut) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!isLockedOut) timer.cancel();
        notifyListeners();
      });
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _ticker?.cancel();
    super.dispose();
  }
}
