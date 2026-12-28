// PBKDF2 / AES
const pbkdf2Iterations = 10000;
const keyLengthBytes = 32; // 256 bit
const saltLengthBytes = 16;
const ivLengthBytes = 16;

// PIN
const pinMinLength = 4;
const pinMaxLength = 6;

const autoLockAfter = Duration(seconds: 30);

/// Più lungo mentre si sceglie dove salvare o cercare un backup.
const autoLockWhilePicking = Duration(minutes: 5);
const clipboardClearAfter = Duration(seconds: 30);
const noteAutosaveDelay = Duration(milliseconds: 800);

/// Protezione brute force: dopo N tentativi errati, blocco per la durata.
const lockoutThresholds = <({int attempts, Duration duration})>[
  (attempts: 3, duration: Duration(seconds: 30)),
  (attempts: 5, duration: Duration(minutes: 1)),
  (attempts: 7, duration: Duration(minutes: 2)),
  (attempts: 10, duration: Duration(minutes: 5)),
  (attempts: 15, duration: Duration(minutes: 15)),
];

abstract final class StoreKeys {
  static const salt = 'pbkdf2_salt';
  static const encryptedMasterKey = 'encrypted_master_key';
  static const pinHash = 'pin_hash';
  static const recovery = 'recovery_master_key';
  static const lockoutState = 'lockout_state';
  static const theme = 'app_theme';
  static const biometricMasterKey = 'biometric_master_key';
  static const biometricEnabled = 'biometric_enabled';
}
