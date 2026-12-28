import 'package:flutter_test/flutter_test.dart';
import 'package:securevault/core/bulk_parser.dart';

Credentials item(
  String siteName, [
  String username = '',
  String password = '',
  String? note,
]) => (
  siteName: siteName,
  username: username,
  password: password,
  note: note == null ? null : (text: note, delta: null),
);

void main() {
  test('legge più blocchi e toglie gli spazi ai bordi delle righe', () {
    expect(
      parseBulk(
        '  Google \r\n\tmario@email.com  \r\n  pass word 1 \r\n   \r\n\r\n'
        'Netflix\nluigi\n#x!\n',
      ),
      [
        item('Google', 'mario@email.com', 'pass word 1'),
        item('Netflix', 'luigi', '#x!'),
      ],
    );
  });

  test('note su una o più righe', () {
    expect(
      parseBulk('A\nu\np\nnota\n\nB\nu\np\n uno \ndue\ntre\n\n\nC\nu\np'),
      [
        item('A', 'u', 'p', 'nota'),
        item('B', 'u', 'p', 'uno\ndue\ntre'),
        item('C', 'u', 'p'),
      ],
    );
  });

  test('username e password possono mancare', () {
    expect(
      parseBulk(
        'Niente\n\n\nnota\nnota\n\n'
        'Solo password\n\np\n\n'
        'Solo utente\nu\n\nnota\n\n'
        'Solo nome\n\n\n\n'
        'Completa\nu\np\nnota\n\n'
        'Ultima',
      ),
      [
        item('Niente', '', '', 'nota\nnota'),
        item('Solo password', '', 'p'),
        item('Solo utente', 'u', '', 'nota'),
        item('Solo nome'),
        item('Completa', 'u', 'p', 'nota'),
        item('Ultima'),
      ],
    );
  });

  test('testo vuoto', () {
    expect(parseBulk(' \n\n '), isEmpty);
    expect(parseBulk(''), isEmpty);
  });
}
