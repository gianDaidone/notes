class Folder {
  const Folder({
    required this.id,
    required this.name,
    this.passwordCount = 0,
    this.noteCount = 0,
  });

  final String id;
  final String name;
  final int passwordCount;
  final int noteCount;

  bool get isEmpty => passwordCount == 0 && noteCount == 0;

  /// Per esempio "3 password, 1 nota".
  String get summary => isEmpty
      ? 'Vuota'
      : [
          if (passwordCount > 0) '$passwordCount password',
          if (noteCount > 0) '$noteCount ${noteCount == 1 ? 'nota' : 'note'}',
        ].join(', ');
}

/// Nota di una password. [delta] è il contenuto formattato (Quill Delta), null
/// se è solo testo.
typedef EntryNote = ({String text, List<dynamic>? delta});

/// Voce con la password in chiaro: vive solo in memoria.
class Entry {
  const Entry({
    required this.id,
    required this.siteName,
    required this.username,
    required this.password,
    this.note,
    required this.folderId,
  });

  final String id;
  final String siteName;
  final String username;
  final String password;

  /// Si vede solo aprendo la password: elenchi e ricerca non la usano.
  final EntryNote? note;
  final String? folderId;

  bool matches(String query) =>
      _contains(siteName, query) || _contains(username, query);
}

/// Nota in chiaro: vive solo in memoria.
class Note {
  const Note({
    required this.id,
    this.title = '',
    this.text = '',
    this.delta,
    this.folderId,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String title;

  /// Testo senza formattazione, per anteprima e ricerca.
  final String text;

  /// Contenuto formattato (Quill Delta); null se la nota è nuova.
  final List<dynamic>? delta;

  /// Null = nella Home.
  final String? folderId;
  final int createdAt;
  final int updatedAt;

  bool get isEmpty => title.trim().isEmpty && text.trim().isEmpty;

  /// Titolo, o la prima riga di testo se manca.
  String get displayTitle {
    if (title.trim().isNotEmpty) return title.trim();
    final lines = _lines;
    return lines.isEmpty ? 'Nota senza titolo' : lines.first;
  }

  String get preview {
    final lines = _lines;
    return (title.trim().isEmpty ? lines.skip(1) : lines).join(' ');
  }

  Iterable<String> get _lines =>
      text.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty);

  bool matches(String query) =>
      _contains(title, query) || _contains(text, query);
}

bool _contains(String text, String query) =>
    text.toLowerCase().contains(query.toLowerCase());
