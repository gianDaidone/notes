import 'dart:convert';

typedef Credentials = ({String siteName, String username, String password});

/// Blocco che non si riesce a interpretare; [line] parte da 1.
typedef BulkError = ({int line, String text, int lineCount});

typedef BulkResult = ({List<Credentials> items, List<BulkError> errors});

/// Legge più password incollate insieme: tre righe ciascuna (sito, username,
/// password), separate da almeno una riga vuota. Gli spazi a inizio e fine
/// riga vengono tolti.
BulkResult parseBulk(String input) {
  final lines = [
    for (final line in const LineSplitter().convert(input)) line.trim(),
  ];
  final items = <Credentials>[];
  final errors = <BulkError>[];
  var start = 0;
  while (start < lines.length) {
    if (lines[start].isEmpty) {
      start++;
      continue;
    }
    var end = start;
    while (end < lines.length && lines[end].isNotEmpty) {
      end++;
    }
    final block = lines.sublist(start, end);
    if (block.length == 3) {
      items.add((siteName: block[0], username: block[1], password: block[2]));
    } else {
      errors.add((line: start + 1, text: block[0], lineCount: block.length));
    }
    start = end;
  }
  return (items: items, errors: errors);
}
