import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../core/bulk_parser.dart';
import '../core/crypto.dart';
import 'models.dart';

/// Accesso a cartelle, password e note. Nel database password e note (titolo
/// compreso) sono sempre cifrate. Avvisa chi ascolta a ogni modifica.
class VaultRepository extends ChangeNotifier {
  VaultRepository({required this.masterKey, this.factory, this.path});

  /// Legge la master key corrente; null quando l'app è bloccata.
  final String? Function() masterKey;

  /// Sostituibili nei test.
  final DatabaseFactory? factory;
  final String? path;

  Future<Database>? _db;

  Future<Database> get _database => _db ??= _open();

  Future<Database> _open() async {
    final f = factory ?? databaseFactory;
    return f.openDatabase(
      path ?? p.join(await f.getDatabasesPath(), 'securevault.db'),
      options: OpenDatabaseOptions(
        version: 3,
        onCreate: (db, _) async {
          await _createV1(db);
          await _upgradeToV2(db);
          await _upgradeToV3(db);
        },
        onUpgrade: (db, from, _) async {
          if (from < 2) await _upgradeToV2(db);
          await _upgradeToV3(db);
        },
      ),
    );
  }

  static Future<void> _createV1(Database db) async {
    await db.execute(
      'CREATE TABLE folders (id TEXT PRIMARY KEY, name TEXT NOT NULL, '
      'created_at INTEGER NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE entries (id TEXT PRIMARY KEY, '
      'site_name TEXT NOT NULL, username TEXT NOT NULL, '
      'encrypted_password TEXT NOT NULL, folder_id TEXT, '
      'created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL)',
    );
    await db.execute('CREATE INDEX idx_site_name ON entries(site_name)');
    await db.execute('CREATE INDEX idx_folder_id ON entries(folder_id)');
  }

  /// Aggiunge le note. Le password ora stanno solo nelle cartelle: quelle
  /// rimaste senza finiscono in una cartella dedicata, per non sparire.
  static Future<void> _upgradeToV2(Database db) async {
    await db.execute(
      'CREATE TABLE notes (id TEXT PRIMARY KEY, '
      'encrypted_content TEXT NOT NULL, folder_id TEXT, '
      'created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL)',
    );
    await db.execute('CREATE INDEX idx_note_folder_id ON notes(folder_id)');
    final loose = await db.query('entries', where: 'folder_id IS NULL');
    if (loose.isEmpty) return;
    final id = generateId();
    await db.insert('folders', {
      'id': id,
      'name': 'Senza cartella',
      'created_at': _now,
    });
    await db.update('entries', {'folder_id': id}, where: 'folder_id IS NULL');
  }

  /// Aggiunge la nota alle password.
  static Future<void> _upgradeToV3(Database db) =>
      db.execute('ALTER TABLE entries ADD COLUMN encrypted_note TEXT');

  Future<void> close() async => (await _db)?.close();

  String get _requireKey =>
      masterKey() ?? (throw StateError("L'app è bloccata."));

  static int get _now => DateTime.now().millisecondsSinceEpoch;

  // ── Cartelle ──────────────────────────────────────────────────────────────

  Future<List<Folder>> folders() async {
    final rows = await (await _database).rawQuery(
      'SELECT id, name, '
      '(SELECT COUNT(*) FROM entries WHERE folder_id = f.id) AS passwords, '
      '(SELECT COUNT(*) FROM notes WHERE folder_id = f.id) AS notes '
      'FROM folders f ORDER BY name COLLATE NOCASE ASC',
    );
    return [
      for (final r in rows)
        Folder(
          id: r['id']! as String,
          name: r['name']! as String,
          passwordCount: r['passwords']! as int,
          noteCount: r['notes']! as int,
        ),
    ];
  }

  Future<void> addFolder(String name) async {
    await (await _database).insert('folders', {
      'id': generateId(),
      'name': name.trim(),
      'created_at': _now,
    });
    notifyListeners();
  }

  Future<void> renameFolder(String id, String name) async {
    await (await _database).update(
      'folders',
      {'name': name.trim()},
      where: 'id = ?',
      whereArgs: [id],
    );
    notifyListeners();
  }

  /// Elimina la cartella con tutto il contenuto.
  Future<void> deleteFolder(String id) => _removeFolder(id, (txn) async {
    await txn.delete('entries', where: 'folder_id = ?', whereArgs: [id]);
    await txn.delete('notes', where: 'folder_id = ?', whereArgs: [id]);
  });

  /// Sposta il contenuto in [targetId] (null = Home, solo per le note) e poi
  /// elimina la cartella.
  Future<void> deleteFolderMovingContent(String id, String? targetId) =>
      _removeFolder(id, (txn) async {
        final entries = await txn.query(
          'entries',
          where: 'folder_id = ?',
          whereArgs: [id],
        );
        if (targetId == null && entries.isNotEmpty) {
          throw ArgumentError('Le password devono stare in una cartella.');
        }
        for (final table in ['entries', 'notes']) {
          await txn.update(
            table,
            {'folder_id': targetId},
            where: 'folder_id = ?',
            whereArgs: [id],
          );
        }
      });

  Future<void> _removeFolder(
    String id,
    Future<void> Function(Transaction txn) handleContent,
  ) async {
    await (await _database).transaction((txn) async {
      await handleContent(txn);
      await txn.delete('folders', where: 'id = ?', whereArgs: [id]);
    });
    notifyListeners();
  }

  // ── Password ──────────────────────────────────────────────────────────────

  /// [folderId] null = tutte le cartelle.
  Future<List<Entry>> entries({String? folderId, String query = ''}) async {
    final rows = await (await _database).query(
      'entries',
      where: folderId == null ? null : 'folder_id = ?',
      whereArgs: [?folderId],
      orderBy: 'site_name COLLATE NOCASE ASC',
    );
    return rows
        .map(_toEntry)
        .nonNulls
        .where((e) => query.isEmpty || e.matches(query))
        .toList();
  }

  Future<Entry?> entry(String id) async {
    final rows = await (await _database).query(
      'entries',
      where: 'id = ?',
      whereArgs: [id],
    );
    return rows.isEmpty ? null : _toEntry(rows.first);
  }

  /// Aggiunge una o più password: o tutte o nessuna.
  Future<void> addEntries(List<Credentials> items, String folderId) async {
    final key = _requireKey;
    final now = _now;
    await (await _database).transaction((txn) async {
      for (final item in items) {
        await txn.insert('entries', {
          'id': generateId(),
          ..._entryValues(item, folderId, key),
          'created_at': now,
          'updated_at': now,
        });
      }
    });
    notifyListeners();
  }

  Future<void> updateEntry(String id, Credentials item, String folderId) async {
    await (await _database).update(
      'entries',
      {..._entryValues(item, folderId, _requireKey), 'updated_at': _now},
      where: 'id = ?',
      whereArgs: [id],
    );
    notifyListeners();
  }

  Future<void> deleteEntry(String id) => _delete('entries', id);

  Map<String, Object?> _entryValues(
    Credentials item,
    String folderId,
    String key,
  ) => {
    'site_name': item.siteName.trim(),
    'username': item.username.trim(),
    'encrypted_password': encryptText(item.password, key),
    'encrypted_note': switch (item.note) {
      null => null,
      (:final text, :final delta) => encryptText(
        jsonEncode({'text': text, 'delta': delta}),
        key,
      ),
    },
    'folder_id': folderId,
  };

  Entry? _toEntry(Map<String, Object?> row) {
    final password = _decrypt(row['encrypted_password']);
    if (password == null) return null;
    return Entry(
      id: row['id']! as String,
      siteName: row['site_name']! as String,
      username: row['username']! as String,
      password: password,
      note: _toEntryNote(row['encrypted_note']),
      folderId: row['folder_id'] as String?,
    );
  }

  EntryNote? _toEntryNote(Object? blob) {
    final content = blob == null ? null : _decrypt(blob);
    if (content == null) return null;
    final json = jsonDecode(content) as Map<String, dynamic>;
    return (
      text: json['text'] as String,
      delta: json['delta'] as List<dynamic>?,
    );
  }

  // ── Note ──────────────────────────────────────────────────────────────────

  Future<List<Note>> allNotes({String query = ''}) => _notes(null, null, query);

  /// Note di una cartella; [folderId] null = quelle nella Home.
  Future<List<Note>> notesIn(String? folderId, {String query = ''}) =>
      folderId == null
      ? _notes('folder_id IS NULL', null, query)
      : _notes('folder_id = ?', [folderId], query);

  Future<List<Note>> _notes(
    String? where,
    List<Object?>? args,
    String query,
  ) async {
    final rows = await (await _database).query(
      'notes',
      where: where,
      whereArgs: args,
      orderBy: 'updated_at DESC',
    );
    return rows
        .map(_toNote)
        .nonNulls
        .where((n) => query.isEmpty || n.matches(query))
        .toList();
  }

  /// Crea la nota o sostituisce quella con lo stesso id.
  Future<void> saveNote(Note note) async {
    final content = encryptText(
      jsonEncode({'title': note.title, 'text': note.text, 'delta': note.delta}),
      _requireKey,
    );
    await (await _database).insert('notes', {
      'id': note.id,
      'encrypted_content': content,
      'folder_id': note.folderId,
      'created_at': note.createdAt,
      'updated_at': note.updatedAt,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    notifyListeners();
  }

  Future<void> deleteNote(String id) => _delete('notes', id);

  Note? _toNote(Map<String, Object?> row) {
    final content = _decrypt(row['encrypted_content']);
    if (content == null) return null;
    final Map<String, dynamic> json;
    try {
      json = jsonDecode(content) as Map<String, dynamic>;
    } on FormatException {
      return null;
    }
    return Note(
      id: row['id']! as String,
      title: json['title'] as String,
      text: json['text'] as String,
      delta: json['delta'] as List<dynamic>?,
      folderId: row['folder_id'] as String?,
      createdAt: row['created_at']! as int,
      updatedAt: row['updated_at']! as int,
    );
  }

  // ── Backup ────────────────────────────────────────────────────────────────

  /// Tutto il contenuto in chiaro, da cifrare prima di scriverlo su file.
  Future<Map<String, dynamic>> exportContent() async {
    _requireKey;
    final db = await _database;
    final folders = await db.query('folders');
    final entries = await db.query('entries');
    final notes = await db.query('notes');
    return {
      'folders': folders,
      'entries': [
        for (final row in entries)
          if (_decrypt(row['encrypted_password']) case final password?)
            {
                ...row,
                'password': password,
                'note': switch (row['encrypted_note']) {
                  null => null,
                  final blob => _decrypt(blob),
                },
              }
              ..remove('encrypted_password')
              ..remove('encrypted_note'),
      ],
      'notes': [
        for (final row in notes)
          if (_decrypt(row['encrypted_content']) case final content?)
            {...row, 'content': content}..remove('encrypted_content'),
      ],
    };
  }

  /// Aggiunge il contenuto di un backup senza toccare quello presente: salta
  /// ciò che c'è già identico e, se una voce è cambiata, tiene entrambe le
  /// versioni. O riesce del tutto o non cambia nulla.
  Future<({int passwords, int notes})> importContent(
    Map<String, dynamic> content,
  ) async {
    final key = _requireKey;
    List<Map<String, dynamic>> rows(String name) =>
        (content[name] as List).cast<Map<String, dynamic>>();

    final added = await (await _database).transaction((txn) async {
      final byId = <String, String>{};
      final byName = <String, String>{};
      for (final f in await txn.query('folders')) {
        final id = f['id']! as String;
        byId[id] = id;
        byName[(f['name']! as String).toLowerCase()] = id;
      }
      Future<String> folderNamed(String name, {String? id, int? at}) async {
        final existing = byName[name.toLowerCase()];
        if (existing != null) return existing;
        final newId = id ?? generateId();
        await txn.insert('folders', {
          'id': newId,
          'name': name,
          'created_at': at ?? _now,
        });
        return byName[name.toLowerCase()] = newId;
      }

      for (final f in rows('folders')) {
        final id = f['id'] as String;
        byId[id] ??= await folderNamed(
          f['name'] as String,
          id: id,
          at: f['created_at'] as int,
        );
      }

      /// Inserisce le righe mancanti di una tabella e dice quante sono.
      /// [secrets] associa i campi in chiaro del backup alle colonne cifrate;
      /// solo il primo è obbligatorio.
      Future<int> merge(
        String table,
        Map<String, String> secrets,
        List<String> columns,
        Future<String?> Function(String? folderId) resolveFolder,
      ) async {
        final ids = <String>{};
        final seen = <String>{};
        String signature(
          Object? scope,
          Map<String, Object?> row,
          List<String?> texts,
        ) => jsonEncode([scope, for (final c in columns) row[c], texts]);
        for (final row in await txn.query(table)) {
          ids.add(row['id']! as String);
          final texts = [
            for (final column in secrets.values)
              switch (row[column]) {
                final String blob => decryptText(blob, key),
                _ => null,
              },
          ];
          if (texts.first == null) continue;
          // La seconda firma è senza i campi facoltativi: se al backup manca
          // solo la nota, qui non c'è niente da recuperare.
          for (final t in [
            texts,
            [texts.first, for (final _ in texts.skip(1)) null],
          ]) {
            seen
              ..add(signature(['id', row['id']], row, t))
              ..add(signature(['folder', row['folder_id']], row, t));
          }
        }
        var count = 0;
        for (final row in rows(table)) {
          final id = row['id'] as String;
          final texts = [
            for (final field in secrets.keys) row[field] as String?,
          ];
          final folderId = await resolveFolder(row['folder_id'] as String?);
          if (seen.contains(signature(['id', id], row, texts)) ||
              seen.contains(signature(['folder', folderId], row, texts))) {
            continue;
          }
          await txn.insert(table, {
            'id': ids.add(id) ? id : generateId(),
            for (final c in columns) c: row[c],
            for (final (i, column) in secrets.values.indexed)
              column: switch (texts[i]) {
                null => null,
                final text => encryptText(text, key),
              },
            'folder_id': folderId,
            'created_at': row['created_at'],
            'updated_at': row['updated_at'],
          });
          count++;
        }
        return count;
      }

      return (
        passwords: await merge(
          'entries',
          {'password': 'encrypted_password', 'note': 'encrypted_note'},
          ['site_name', 'username'],
          (id) async => byId[id] ?? await folderNamed('Senza cartella'),
        ),
        notes: await merge(
          'notes',
          {'content': 'encrypted_content'},
          const [],
          (id) async => byId[id],
        ),
      );
    });
    notifyListeners();
    return added;
  }

  Future<void> _delete(String table, String id) async {
    await (await _database).delete(table, where: 'id = ?', whereArgs: [id]);
    notifyListeners();
  }

  String? _decrypt(Object? blob) {
    final key = masterKey();
    return key == null ? null : decryptText(blob! as String, key);
  }
}
