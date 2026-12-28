import 'package:flutter_test/flutter_test.dart';
import 'package:securevault/state/app_updater.dart';

void main() {
  test('confronto fra versioni', () {
    expect(isNewerVersion('1.4.0', '1.3.1'), isTrue);
    expect(isNewerVersion('1.10.0', '1.9.9'), isTrue);
    expect(isNewerVersion('2.0', '1.9.9'), isTrue);
    expect(isNewerVersion('1.4.0', '1.4.0'), isFalse);
    expect(isNewerVersion('1.4', '1.4.0'), isFalse);
    expect(isNewerVersion('1.3.9', '1.4.0'), isFalse);
  });

  test('accetta solo un APK della repository con impronta', () {
    final asset = {
      'name': 'SecureVault-1.5.0.apk',
      'browser_download_url':
          'https://github.com/gianDaidone/notes/releases/download/v1.5.0/a.apk',
      'digest': 'sha256:${'ab' * 32}',
      'size': 10,
    };
    Map<String, dynamic> release(Map<String, Object?> change) => {
      'tag_name': 'v1.5.0',
      'assets': [
        {'name': 'note.txt'},
        {...asset, ...change},
      ],
    };
    final parsed = parseRelease(release({}));
    expect((parsed.version, parsed.sha256), ('1.5.0', 'ab' * 32));
    for (final change in <Map<String, Object?>>[
      {'digest': null},
      {'digest': 'md5:abc'},
      {'browser_download_url': 'https://example.com/a.apk'},
      {'name': 'a.zip'},
    ]) {
      expect(() => parseRelease(release(change)), throwsFormatException);
    }
    expect(() => parseRelease({'message': 'x'}), throwsFormatException);
  });
}
