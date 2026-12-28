import 'package:flutter_test/flutter_test.dart';
import 'package:securevault/core/bulk_parser.dart';

void main() {
  test('legge più blocchi e toglie gli spazi ai bordi delle righe', () {
    final result = parseBulk(
      '  Google \r\n\tmario@email.com  \r\n  pass word 1 \r\n   \r\n\r\n'
      'Netflix\nluigi\n#x!\n',
    );
    expect(result.errors, isEmpty);
    expect(result.items, [
      (
        siteName: 'Google',
        username: 'mario@email.com',
        password: 'pass word 1',
      ),
      (siteName: 'Netflix', username: 'luigi', password: '#x!'),
    ]);
  });

  test('segnala i blocchi incompleti con la riga giusta', () {
    final result = parseBulk('A\nb\nc\n\nD\ne\n\nF\ng\nh\ni');
    expect(result.items, hasLength(1));
    expect(result.errors, [
      (line: 5, text: 'D', lineCount: 2),
      (line: 8, text: 'F', lineCount: 4),
    ]);
  });

  test('testo vuoto', () {
    expect(parseBulk(' \n\n ').items, isEmpty);
    expect(parseBulk('').errors, isEmpty);
  });
}
