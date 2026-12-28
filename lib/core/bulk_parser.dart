import 'dart:convert';

import '../data/models.dart';

typedef Credentials = ({
  String siteName,
  String username,
  String password,
  EntryNote? note,
});

/// Legge più password incollate insieme. Conta la posizione delle righe: sito,
/// username, password e poi la nota, anche su più righe, fino alla prima riga
/// vuota. Username e password mancanti si indicano con una riga vuota. Gli
/// spazi a inizio e fine riga vengono tolti.
List<Credentials> parseBulk(String input) {
  final lines = [
    for (final line in const LineSplitter().convert(input)) line.trim(),
  ];
  String lineAt(int i) => i < lines.length ? lines[i] : '';

  final items = <Credentials>[];
  var i = 0;
  while (i < lines.length) {
    if (lines[i].isEmpty) {
      i++;
      continue;
    }
    var end = i + 3;
    while (lineAt(end).isNotEmpty) {
      end++;
    }
    final note = lines.skip(i + 3).take(end - i - 3).join('\n');
    items.add((
      siteName: lines[i],
      username: lineAt(i + 1),
      password: lineAt(i + 2),
      note: note.isEmpty ? null : (text: note, delta: null),
    ));
    i = end;
  }
  return items;
}
