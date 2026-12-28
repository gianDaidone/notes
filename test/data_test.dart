import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:securevault/core/backup.dart';
import 'package:securevault/core/crypto.dart';
import 'package:securevault/data/models.dart';
import 'package:securevault/data/vault_repository.dart';
import 'package:securevault/state/auth_controller.dart';
import 'package:securevault/state/biometrics.dart';
import 'package:securevault/state/lockout_controller.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fakes.dart';

void main() {
  sqfliteFfiInit();

  group('VaultRepository', () {
    late VaultRepository vault;
    String? key;

    setUp(() {
      key = generateMasterKey();
      vault = VaultRepository(
        masterKey: () => key,
        factory: databaseFactoryFfi,
        path: inMemoryDatabasePath,
      );
    });
    tearDown(() => vault.close());

    Future<Folder> folder(String name) async {
      await vault.addFolder(name);
      return (await vault.folders()).firstWhere((f) => f.name == name);
    }

    Future<void> add(String site, Folder f, {String user = 'u'}) =>
        vault.addEntries([
          (siteName: site, username: user, password: 'pw-$site', note: null),
        ], f.id);

    Note note(String id, {String text = '', String? folderId, int at = 1}) =>
        Note(
          id: id,
          title: 'Titolo $id',
          text: text,
          delta: [
            {'insert': '$text\n'},
          ],
          folderId: folderId,
          createdAt: 1,
          updatedAt: at,
        );

    test('backup: ripristino su un altro telefono e sullo stesso', () async {
      final work = await folder('Lavoro');
      await add('Google', work);
      await vault.saveNote(note('n1', text: 'latte', folderId: work.id));
      await vault.saveNote(note('n2', text: 'pane'));

      final code = generateRecoveryCode();
      final salt = generateSalt();
      final wrapped = encryptMasterKey(key!, derivePinKey(code, salt));
      final file = await encodeBackup(
        await vault.exportContent(),
        masterKey: key!,
        recoveryKey: '$salt|$wrapped',
      );
      for (final secret in ['Google', 'Lavoro', 'latte', key!, code]) {
        expect(file, isNot(contains(secret)));
      }
      checkBackup(file);
      expect(await decodeBackup(file, generateRecoveryCode()), isNull);

      final content = (await decodeBackup(file, code.toLowerCase()))!;

      // Stesso telefono: identico, quindi nulla da aggiungere.
      expect(await vault.importContent(content), (passwords: 0, notes: 0));

      // Password cambiata dopo il backup: restano entrambe.
      final entry = (await vault.entries()).single;
      await vault.updateEntry(entry.id, (
        siteName: 'Google',
        username: 'u',
        password: 'nuova',
        note: null,
      ), work.id);
      expect(await vault.importContent(content), (passwords: 1, notes: 0));
      expect((await vault.entries()).map((e) => e.password).toSet(), {
        'nuova',
        'pw-Google',
      });
      expect(await vault.importContent(content), (passwords: 0, notes: 0));

      // Altro telefono, con un'altra master key e una cartella omonima.
      await vault.close();
      key = generateMasterKey();
      vault = VaultRepository(
        masterKey: () => key,
        factory: databaseFactoryFfi,
        path: inMemoryDatabasePath,
      );
      final other = await folder('lavoro');
      expect(await vault.importContent(content), (passwords: 1, notes: 2));
      expect((await vault.folders()).single.id, other.id);
      expect(
        (await vault.entries(folderId: other.id)).single.password,
        'pw-Google',
      );
      final restored = (await vault.notesIn(other.id)).single;
      expect(restored.text, 'latte');
      expect(restored.delta, isNotNull);
      expect((await vault.notesIn(null)).single.text, 'pane');
    });

    test('backup: file estranei, rovinati o più recenti', () async {
      final code = generateRecoveryCode();
      final salt = generateSalt();
      final file = await encodeBackup(
        await vault.exportContent(),
        masterKey: key!,
        recoveryKey:
            '$salt|${encryptMasterKey(key!, derivePinKey(code, salt))}',
      );
      Matcher problem(BackupProblem p) =>
          throwsA(isA<BackupException>().having((e) => e.problem, 'p', p));
      for (final bad in ['', 'ciao', '[]', '{"a":1}', file.substring(9)]) {
        expect(() => checkBackup(bad), problem(BackupProblem.notABackup));
      }
      expect(
        () => checkBackup(file.replaceFirst('"version":2', '"version":3')),
        problem(BackupProblem.newerVersion),
      );
      final json = jsonDecode(file) as Map<String, dynamic>;
      expect(
        () => checkBackup(jsonEncode({...json}..remove('data'))),
        problem(BackupProblem.damaged),
      );
      final data = json['data'] as String;
      json['data'] = (data.startsWith('A') ? 'B' : 'A') + data.substring(1);
      await expectLater(
        decodeBackup(jsonEncode(json), code),
        problem(BackupProblem.damaged),
      );
    });

    test('password: ordine, ricerca, modifica, eliminazione', () async {
      final work = await folder('Lavoro');
      final home = await folder('Casa');
      await add('zoom', work);
      await add('Amazon', home, user: 'mario@email.com');
      await add('google', work);

      Future<List<String>> sites({
        String? folderId,
        String query = '',
      }) async => [
        for (final e in await vault.entries(folderId: folderId, query: query))
          e.siteName,
      ];
      expect(await sites(), ['Amazon', 'google', 'zoom']);
      expect(await sites(folderId: work.id), ['google', 'zoom']);
      expect(await sites(query: 'MARIO'), ['Amazon']);
      expect(await sites(folderId: work.id, query: 'mario'), isEmpty);

      final id = (await vault.entries(query: 'zoom')).single.id;
      await vault.updateEntry(id, (
        siteName: ' Zoom ',
        username: 'v',
        password: ' nuova ',
        note: null,
      ), home.id);
      final entry = (await vault.entry(id))!;
      expect(
        (entry.siteName, entry.password, entry.folderId),
        ('Zoom', ' nuova ', home.id),
      );
      await vault.deleteEntry(id);
      expect(await vault.entry(id), isNull);
    });

    test('password senza username e password, con nota cifrata', () async {
      final f = await folder('A');
      final delta = [
        {
          'insert': 'domanda',
          'attributes': {'bold': true},
        },
        {'insert': ' gatto\n'},
      ];
      await vault.addEntries([
        (
          siteName: 'Banca',
          username: '',
          password: '',
          note: (text: 'domanda gatto', delta: delta),
        ),
      ], f.id);
      final entry = (await vault.entries()).single;
      expect((entry.username, entry.password), ('', ''));
      expect(entry.note!.text, 'domanda gatto');
      expect(entry.note!.delta, delta);
      expect(await vault.entries(query: 'gatto'), isEmpty);
      expect(await vault.allNotes(), isEmpty);
      final content = await vault.exportContent();

      await vault.updateEntry(entry.id, (
        siteName: 'Banca',
        username: '',
        password: '',
        note: null,
      ), f.id);
      expect((await vault.entry(entry.id))!.note, isNull);

      // La nota tolta si recupera dal backup, una volta sola.
      expect(await vault.importContent(content), (passwords: 1, notes: 0));
      expect(await vault.importContent(content), (passwords: 0, notes: 0));

      // Backup della versione 1, senza note: qui non manca nulla.
      final old = {
        ...content,
        'entries': [
          for (final e in content['entries'] as List)
            {...e as Map<String, dynamic>}..remove('note'),
        ],
      };
      expect(await vault.importContent(old), (passwords: 0, notes: 0));

      await vault.deleteFolder(f.id);
      expect(await vault.importContent(old), (passwords: 1, notes: 0));
      expect((await vault.entries()).single.note, isNull);
    });

    test('note: cifrate, aggiornate sul posto, cercabili', () async {
      final work = await folder('Lavoro');
      await vault.saveNote(note('a', text: 'latte e pane'));
      await vault.saveNote(note('b', text: 'riunione', folderId: work.id));
      await vault.saveNote(note('a', text: 'latte e uova', at: 2));

      expect((await vault.notesIn(null)).single.text, 'latte e uova');
      expect((await vault.notesIn(work.id)).single.id, 'b');
      expect((await vault.allNotes()).map((n) => n.id), ['a', 'b']);
      expect((await vault.allNotes(query: 'RIUNIONE')).single.id, 'b');

      key = generateMasterKey();
      expect(await vault.allNotes(), isEmpty);
    });

    test('eliminare una cartella: tutto, o spostando il contenuto', () async {
      final a = await folder('A');
      final b = await folder('B');
      await add('x', a);
      await vault.saveNote(note('n', folderId: a.id));
      expect((await vault.folders()).first.summary, '1 password, 1 nota');

      await expectLater(
        vault.deleteFolderMovingContent(a.id, null),
        throwsArgumentError,
      );
      expect(await vault.folders(), hasLength(2));

      await vault.deleteFolderMovingContent(a.id, b.id);
      final moved = (await vault.folders()).single;
      expect((moved.id, moved.summary), (b.id, '1 password, 1 nota'));

      await vault.deleteFolder(b.id);
      expect(await vault.folders(), isEmpty);
      expect(await vault.entries(), isEmpty);
      expect(await vault.allNotes(), isEmpty);
    });

    test('da bloccato non salva e non decifra', () async {
      final f = await folder('A');
      await add('x', f);
      key = null;
      await expectLater(add('y', f), throwsStateError);
      await expectLater(vault.saveNote(note('n')), throwsStateError);
      expect(await vault.entries(), isEmpty);
    });
  });

  test('aggiornamento dalla versione 1 senza perdere password', () async {
    final dir = await Directory.systemTemp.createTemp('securevault_test');
    final path = '${dir.path}/v1.db';
    final key = generateMasterKey();
    final old = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          await db.execute(
            'CREATE TABLE folders (id TEXT PRIMARY KEY, name TEXT NOT NULL, '
            'created_at INTEGER NOT NULL)',
          );
          await db.execute(
            'CREATE TABLE entries (id TEXT PRIMARY KEY, site_name TEXT NOT '
            'NULL, username TEXT NOT NULL, encrypted_password TEXT NOT NULL, '
            'folder_id TEXT, created_at INTEGER NOT NULL, updated_at INTEGER '
            'NOT NULL)',
          );
          await db.insert('entries', {
            'id': '1',
            'site_name': 'Google',
            'username': 'u',
            'encrypted_password': encryptText('segreto', key),
            'created_at': 1,
            'updated_at': 1,
          });
        },
      ),
    );
    await old.close();

    final vault = VaultRepository(
      masterKey: () => key,
      factory: databaseFactoryFfi,
      path: path,
    );
    final folder = (await vault.folders()).single;
    expect(folder.name, 'Senza cartella');
    expect(
      (await vault.entries(folderId: folder.id)).single.password,
      'segreto',
    );
    await vault.close();
    await dir.delete(recursive: true);
  });

  test('aggiornamento dalla versione 2: arrivano le note', () async {
    final dir = await Directory.systemTemp.createTemp('securevault_test');
    final path = '${dir.path}/v2.db';
    final key = generateMasterKey();
    final old = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 2,
        onCreate: (db, _) async {
          for (final sql in [
            'CREATE TABLE folders (id TEXT PRIMARY KEY, name TEXT NOT NULL, '
                'created_at INTEGER NOT NULL)',
            'CREATE TABLE entries (id TEXT PRIMARY KEY, site_name TEXT NOT '
                'NULL, username TEXT NOT NULL, encrypted_password TEXT NOT '
                'NULL, folder_id TEXT, created_at INTEGER NOT NULL, '
                'updated_at INTEGER NOT NULL)',
            'CREATE TABLE notes (id TEXT PRIMARY KEY, encrypted_content TEXT '
                'NOT NULL, folder_id TEXT, created_at INTEGER NOT NULL, '
                'updated_at INTEGER NOT NULL)',
            "INSERT INTO folders VALUES ('f', 'Lavoro', 1)",
          ]) {
            await db.execute(sql);
          }
          await db.insert('entries', {
            'id': '1',
            'site_name': 'Google',
            'username': 'u',
            'encrypted_password': encryptText('segreto', key),
            'folder_id': 'f',
            'created_at': 1,
            'updated_at': 1,
          });
        },
      ),
    );
    await old.close();

    final vault = VaultRepository(
      masterKey: () => key,
      factory: databaseFactoryFfi,
      path: path,
    );
    final entry = (await vault.entries()).single;
    expect((entry.password, entry.note), ('segreto', null));
    await vault.updateEntry('1', (
      siteName: 'Google',
      username: 'u',
      password: 'segreto',
      note: (text: 'ciao', delta: null),
    ), 'f');
    expect((await vault.entries()).single.note!.text, 'ciao');
    await vault.close();
    await dir.delete(recursive: true);
  });

  group('AuthController', () {
    test('configurazione, sblocco e cambio PIN', () async {
      final store = MemoryStore();
      var auth = AuthController(store, FakeBiometrics());
      await auth.init();
      expect(auth.status, AuthStatus.firstLaunch);
      await auth.setupPin('1234');
      await auth.continueSetup();
      final key = auth.masterKey;
      expect(auth.status, AuthStatus.unlocked);
      expect(store.data.values.any((v) => v.contains(key!)), isFalse);

      auth.lock();
      expect(auth.masterKey, isNull);
      expect(await auth.unlock('0000'), isFalse);
      expect(await auth.unlock('1234'), isTrue);
      expect(auth.masterKey, key);

      expect(await auth.changePin('0000', '5678'), isFalse);
      expect(await auth.changePin('1234', '5678'), isTrue);

      auth = AuthController(store, FakeBiometrics()); // riavvio
      await auth.init();
      expect(auth.status, AuthStatus.locked);
      expect(await auth.unlock('1234'), isFalse);
      expect(await auth.unlock('5678'), isTrue);
      expect(auth.masterKey, key);
    });

    test('la biometria sostituisce il PIN e resta valida se cambia', () async {
      final store = MemoryStore();
      final bio = FakeBiometrics(available: true);
      var auth = AuthController(store, bio);
      await auth.init();
      await auth.setupPin('1234');
      expect(auth.status, AuthStatus.showRecoveryCode);
      await auth.continueSetup();
      expect(auth.status, AuthStatus.offerBiometrics);
      expect(await auth.enableBiometrics(), isTrue);
      auth.finishSetup();
      final key = auth.masterKey;
      await auth.changePin('1234', '5678');

      auth = AuthController(store, bio); // riavvio
      await auth.init();
      expect(auth.biometricsEnabled, isTrue);
      bio.succeeds = false;
      expect(await auth.unlockWithBiometrics(), isFalse);
      expect(auth.status, AuthStatus.locked);
      bio.succeeds = true;
      expect(await auth.unlockWithBiometrics(), isTrue);
      expect((auth.status, auth.masterKey), (AuthStatus.unlocked, key));
    });

    test('PIN dimenticato: codice di recupero', () async {
      final store = MemoryStore();
      var auth = AuthController(store, FakeBiometrics());
      await auth.init();
      await auth.setupPin('1234');
      final key = auth.masterKey;
      final code = generateRecoveryCode();
      await auth.saveRecoveryCode(code);
      expect(store.data.values.any((v) => v.contains(code)), isFalse);
      await auth.changePin('1234', '4321'); // il codice resta valido

      auth = AuthController(store, FakeBiometrics()); // riavvio
      await auth.init();
      expect(auth.hasRecoveryCode, isTrue);
      expect(await auth.recoverWithCode(generateRecoveryCode()), isFalse);
      expect(await auth.resetPin('5678'), isFalse);

      final typed = recoveryCodeGroups(code)
          .join(' - ')
          .toLowerCase()
          .replaceAll('0', 'o')
          .replaceAll('1', 'l');
      expect(await auth.recoverWithCode(typed), isTrue);
      expect(auth.masterKey, isNull); // non apre nulla prima del nuovo PIN
      expect(await auth.resetPin('5678'), isTrue);
      expect(auth.masterKey, key);

      auth.lock();
      expect(await auth.unlock('4321'), isFalse);
      expect(await auth.unlock('5678'), isTrue);

      // Un codice nuovo annulla il precedente.
      await auth.saveRecoveryCode(generateRecoveryCode());
      expect(await auth.recoverWithCode(code), isFalse);
    });

    test('PIN dimenticato: biometria, e scadenza con il blocco', () async {
      final auth = AuthController(
        MemoryStore(),
        FakeBiometrics(available: true),
      );
      await auth.init();
      await auth.setupPin('1234');
      await auth.enableBiometrics();
      auth.lock();
      expect(await auth.recoverWithBiometrics(), isTrue);
      expect(auth.shouldAutoLock, isTrue);
      auth.lock();
      expect(await auth.resetPin('5678'), isFalse);
      expect(await auth.recoverWithBiometrics(), isTrue);
      expect(await auth.resetPin('5678'), isTrue);
      auth.lock();
      expect(await auth.unlock('5678'), isTrue);
    });

    test('con una nuova impronta si torna al PIN', () async {
      final bio = FakeBiometrics(available: true);
      final auth = AuthController(MemoryStore(), bio);
      await auth.init();
      await auth.setupPin('1234');
      await auth.enableBiometrics();
      auth.lock();
      bio.invalidated = true;
      await expectLater(
        auth.unlockWithBiometrics(),
        throwsA(isA<BiometricsInvalidated>()),
      );
      expect(auth.biometricsEnabled, isFalse);
      expect(await auth.unlock('1234'), isTrue);
    });
  });

  test('il blocco per tentativi errati cresce e resta al riavvio', () async {
    final store = MemoryStore();
    final lockout = LockoutController(store);
    await lockout.load();
    await lockout.recordFailedAttempt();
    await lockout.recordFailedAttempt();
    expect(lockout.isLockedOut, isFalse);
    await lockout.recordFailedAttempt();
    expect(lockout.remaining.inSeconds, inInclusiveRange(28, 30));
    lockout.dispose();

    final restarted = LockoutController(store);
    await restarted.load();
    expect(restarted.isLockedOut, isTrue);
    await restarted.recordFailedAttempt();
    await restarted.recordFailedAttempt();
    expect(restarted.remaining.inSeconds, inInclusiveRange(58, 60));
    await restarted.reset();
    expect(restarted.isLockedOut, isFalse);
    restarted.dispose();
  });
}
