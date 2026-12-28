import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:securevault/app.dart';
import 'package:securevault/data/vault_repository.dart';
import 'package:securevault/state/app_scope.dart';
import 'package:securevault/state/auth_controller.dart';
import 'package:securevault/state/theme_controller.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fakes.dart';

void main() {
  sqfliteFfiInit();

  late MemoryStore store;
  late FakeBiometrics bio;
  late AuthController auth;
  late VaultRepository vault;

  Future<void> start(WidgetTester tester, {bool biometrics = false}) async {
    tester.view
      ..physicalSize = const Size(1080, 2400)
      ..devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    store = MemoryStore();
    bio = FakeBiometrics(available: biometrics);
    auth = AuthController(store, bio);
    vault = VaultRepository(
      masterKey: () => auth.masterKey,
      // Una factory per test, così ognuno ha il suo database in memoria.
      factory: createDatabaseFactoryFfi(noIsolate: true),
      path: inMemoryDatabasePath,
    );
    await tester.pumpWidget(
      AppScope(
        store: store,
        auth: auth,
        vault: vault,
        theme: ThemeController(store),
        child: const SecureVaultApp(),
      ),
    );
  }

  /// Lascia avanzare il lavoro reale (isolate, database).
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> waitFor(WidgetTester tester, Finder finder) async {
    for (var i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(finder, findsWidgets);
    await settle(tester);
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await settle(tester);
  }

  Future<void> enterPin(WidgetTester tester, String pin) async {
    for (final digit in pin.split('')) {
      await tester.tap(find.text(digit));
      await tester.pump();
    }
    await tester.tap(find.bySemanticsLabel('Conferma'));
    await tester.pump();
  }

  Future<void> setup(WidgetTester tester) async {
    await waitFor(tester, find.text('Crea un PIN'));
    await enterPin(tester, '1234');
    await waitFor(tester, find.text('Ripeti il PIN'));
    await enterPin(tester, '1234');
    await waitFor(tester, find.text('Ho salvato il codice'));
    await tester.tap(find.text('Ho salvato il codice'));
  }

  /// Passa a un'altra app e torna dopo [duration].
  Future<void> leaveFor(
    WidgetTester tester,
    Duration duration, {
    Future<void> Function()? beforeReturning,
  }) async {
    const states = [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ];
    states.forEach(tester.binding.handleAppLifecycleStateChanged);
    await settle(tester);
    await tester.pump(duration);
    await beforeReturning?.call();
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
  }

  Future<void> addFolder(WidgetTester tester, String name) async {
    await tap(tester, find.byTooltip('Aggiungi'));
    await tap(tester, find.text('Cartella'));
    await tester.enterText(find.byType(TextField).last, name);
    await tester.pump();
    await tap(tester, find.text('Crea'));
    await waitFor(tester, find.text(name));
  }

  testWidgets('cartella, password con copia, blocco', (tester) async {
    final copied = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('securevault/clipboard'),
      (call) async {
        copied.add((call.arguments as Map)['text']);
        return null;
      },
    );
    await start(tester);
    await setup(tester);
    await waitFor(tester, find.text('Inizia da una cartella'));
    expect(find.text('Tutte le password'), findsNothing);

    await addFolder(tester, 'Lavoro');
    await tap(tester, find.text('Lavoro'));
    await tap(tester, find.byTooltip('Aggiungi'));
    await tap(tester, find.text('Password'));
    expect(find.textContaining('Genera'), findsNothing);
    await tap(tester, find.text('Salva password'));
    expect(find.text('Nome sito obbligatorio'), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(0), 'Google');
    await tester.enterText(find.byType(TextField).at(1), 'mario@email.com');
    await tester.enterText(find.byType(TextField).at(2), 'segreta');
    await tester.pump();
    await tap(tester, find.byTooltip('Copia password'));
    expect(copied, ['segreta']);
    await tap(tester, find.text('Salva password'));
    await waitFor(tester, find.text('mario@email.com'));

    // Il blocco chiude tutte le schermate aperte.
    await tap(tester, find.text('Google'));
    expect(find.text('Salva modifiche'), findsOneWidget);
    auth.lock();
    await waitFor(tester, find.text('Inserisci il PIN'));
    expect(find.text('Salva modifiche'), findsNothing);
    await enterPin(tester, '1234');
    await waitFor(tester, find.text('1 password'));
  });

  testWidgets('più password insieme e ricerca dalla Home', (tester) async {
    await start(tester);
    await setup(tester);
    await waitFor(tester, find.text('Inizia da una cartella'));
    await addFolder(tester, 'Lavoro');
    await tap(tester, find.text('Lavoro'));
    await tap(tester, find.byTooltip('Aggiungi'));
    await tap(tester, find.text('Più password insieme'));

    await tester.enterText(find.byType(TextField), 'A\n\n\nuna\nnota');
    await tester.pump();
    expect(
      find.text('Senza username, senza password\nNota: una nota'),
      findsOneWidget,
    );
    await tester.enterText(
      find.byType(TextField),
      ' Google \nmario\np1\n\nNetflix\nluigi\np2',
    );
    await tester.pump();
    await tap(tester, find.text('Aggiungi 2 password'));
    await waitFor(tester, find.text('Netflix'));

    await tester.tap(find.byType(BackButton));
    await settle(tester);
    expect(find.text('2 password'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'luigi');
    await waitFor(tester, find.text('Netflix'));
    expect(find.text('Google'), findsNothing);
    await tester.enterText(find.byType(TextField), 'nulla');
    await waitFor(tester, find.text('Nessun risultato'));
  });

  testWidgets('nota formattata dentro una password', (tester) async {
    await start(tester);
    await setup(tester);
    await waitFor(tester, find.text('Inizia da una cartella'));
    await addFolder(tester, 'Lavoro');
    await tap(tester, find.text('Lavoro'));
    await tap(tester, find.byTooltip('Aggiungi'));
    await tap(tester, find.text('Password'));
    await tester.enterText(find.byType(TextField).at(0), 'Banca');
    expect(find.byTooltip('Grassetto'), findsNothing);

    await tap(tester, find.byType(QuillEditor));
    expect(find.byTooltip('Grassetto'), findsOneWidget);
    expect(find.byTooltip('Titolo'), findsNothing);
    tester
        .widget<QuillEditor>(find.byType(QuillEditor))
        .controller
        .replaceText(
          0,
          0,
          'codice cliente',
          const TextSelection(baseOffset: 0, extentOffset: 14),
        );
    await tester.pump();
    await tap(tester, find.byTooltip('Grassetto'));

    // Uscendo senza salvare si viene avvisati.
    await tap(tester, find.byType(BackButton));
    expect(find.text('Uscire senza salvare?'), findsOneWidget);
    await tap(tester, find.text('Annulla'));
    await tester.ensureVisible(find.text('Salva password'));
    await tap(tester, find.text('Salva password'));
    await waitFor(tester, find.text('Banca'));
    expect(find.textContaining('codice cliente'), findsNothing);
    final saved = (await tester.runAsync(vault.entries))!.single;
    expect(saved.note!.text, 'codice cliente');
    expect(saved.note!.delta.toString(), contains('bold: true'));

    // Riaperta senza modifiche si chiude subito.
    await tap(tester, find.text('Banca'));
    expect(
      tester
          .widget<QuillEditor>(find.byType(QuillEditor))
          .controller
          .document
          .toPlainText(),
      'codice cliente\n',
    );
    await tap(tester, find.byType(BackButton));
    expect(find.text('Uscire senza salvare?'), findsNothing);
    expect(find.text('Salva modifiche'), findsNothing);
  });

  testWidgets('la nota si salva uscendo e quando si passa ad altre app', (
    tester,
  ) async {
    await start(tester);
    await setup(tester);
    await waitFor(tester, find.text('Inizia da una cartella'));

    // Aperta e lasciata vuota: non viene creata.
    await tap(tester, find.byTooltip('Aggiungi'));
    await tap(tester, find.text('Nota'));
    await tester.tap(find.byType(BackButton));
    await settle(tester);
    expect(find.text('Inizia da una cartella'), findsOneWidget);

    await tap(tester, find.byTooltip('Aggiungi'));
    await tap(tester, find.text('Nota'));
    await tester.enterText(find.byType(TextField), 'Spesa');
    final editor = tester
        .widget<QuillEditor>(find.byType(QuillEditor))
        .controller;
    editor.replaceText(
      0,
      0,
      'latte',
      const TextSelection(baseOffset: 0, extentOffset: 5),
    );
    await tester.pump();
    await tap(tester, find.byTooltip('Grassetto'));
    await tap(tester, find.byTooltip('Elenco puntato'));
    await tester.tap(
      find.byType(BackButton),
    ); // subito, senza aspettare il salvataggio
    await waitFor(tester, find.text('Spesa'));
    final saved = (await tester.runAsync(vault.allNotes))!.single;
    expect(saved.text, 'latte');
    expect(saved.delta.toString(), contains('bold: true'));
    expect(saved.delta.toString(), contains('list: bullet'));

    // In background si salva prima del blocco automatico.
    await tap(tester, find.text('Spesa'));
    await tester.enterText(find.byType(TextField), 'Spesa di sabato');
    await leaveFor(tester, const Duration(seconds: 31));
    expect(auth.status, AuthStatus.locked);
    await waitFor(tester, find.text('Inserisci il PIN'));
    await enterPin(tester, '1234');
    await waitFor(tester, find.text('Spesa di sabato'));
  });

  testWidgets('biometria: proposta, sblocco automatico e PIN di riserva', (
    tester,
  ) async {
    await start(tester, biometrics: true);
    await setup(tester);
    await waitFor(tester, find.text('Attiva la biometria'));
    await tap(tester, find.text('Attiva la biometria'));
    await waitFor(tester, find.text('Inizia da una cartella'));

    auth.lock();
    await waitFor(tester, find.text('Inizia da una cartella'));
    expect(bio.reads, 1);

    // Dopo un blocco voluto l'impronta non viene chiesta da sola.
    auth.lock(byUser: true);
    await waitFor(tester, find.text('Inserisci il PIN'));
    expect(bio.reads, 1);
    bio.succeeds = false;
    await tap(tester, find.bySemanticsLabel('Sblocca con la biometria'));
    expect(auth.status, AuthStatus.locked);
    await enterPin(tester, '1234');
    await waitFor(tester, find.text('Inizia da una cartella'));
  });

  testWidgets('il tempo passato bloccati non riblocca dopo lo sblocco', (
    tester,
  ) async {
    await start(tester);
    await setup(tester);
    await waitFor(tester, find.text('Inizia da una cartella'));

    // Richiesta dell'impronta aperta a lungo: l'app è inattiva ma visibile.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump(const Duration(seconds: 40));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(auth.status, AuthStatus.unlocked);

    // Meno di 30 secondi in un'altra app.
    await leaveFor(tester, const Duration(seconds: 20));
    expect(auth.status, AuthStatus.unlocked);

    // Uscita dall'app già bloccata.
    auth.lock();
    await waitFor(tester, find.text('Inserisci il PIN'));
    await leaveFor(
      tester,
      const Duration(seconds: 40),
      beforeReturning: () => tester.runAsync(() => auth.unlock('1234')),
    );
    expect(auth.status, AuthStatus.unlocked);
  });

  testWidgets('PIN dimenticato: dal codice al nuovo PIN', (tester) async {
    String? code;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('securevault/clipboard'),
      (call) async {
        code = (call.arguments as Map)['text'] as String;
        return null;
      },
    );
    await start(tester);
    await waitFor(tester, find.text('Crea un PIN'));
    await enterPin(tester, '1234');
    await waitFor(tester, find.text('Ripeti il PIN'));
    await enterPin(tester, '1234');
    await waitFor(tester, find.text('Copia codice'));
    await tap(tester, find.text('Copia codice'));
    // Uscire a lungo per salvarlo non lo fa perdere.
    await leaveFor(tester, const Duration(minutes: 2));
    await tap(tester, find.text('Ho salvato il codice'));
    await waitFor(tester, find.text('Inizia da una cartella'));
    await addFolder(tester, 'Lavoro');

    auth.lock();
    await waitFor(tester, find.text('Inserisci il PIN'));
    for (var i = 0; i < 3; i++) {
      await enterPin(tester, '9999');
      await waitFor(tester, find.textContaining('.'));
    }
    await waitFor(tester, find.textContaining('Troppi tentativi'));
    await tap(tester, find.text('PIN dimenticato?'));
    await tester.enterText(find.byType(TextField), '0' * 24);
    await tester.pump();
    await tester.tap(find.text('Continua'));
    await waitFor(tester, find.textContaining('Codice errato'));
    await tester.enterText(find.byType(TextField), code!);
    await tester.pump();
    await tester.tap(find.text('Continua'));
    await waitFor(tester, find.text('Nuovo PIN'));
    await enterPin(tester, '5678');
    await waitFor(tester, find.text('Ripeti il nuovo PIN'));
    await enterPin(tester, '5678');
    await waitFor(tester, find.text('Lavoro'));

    auth.lock();
    await waitFor(tester, find.text('Inserisci il PIN'));
    expect(find.textContaining('Troppi tentativi'), findsNothing);
    await enterPin(tester, '5678');
    await waitFor(tester, find.text('Lavoro'));
  });

  testWidgets('backup e ripristino', (tester) async {
    String? code;
    String? file;
    Object? toOpen = 'non un backup';
    final saved = Completer<bool>();
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('securevault/clipboard'),
      (call) async {
        code = (call.arguments as Map)['text'] as String;
        return null;
      },
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('securevault/backup'),
      (call) async {
        if (call.method == 'open') return toOpen;
        file = (call.arguments as Map)['text'] as String;
        return saved.future;
      },
    );
    await start(tester);
    await waitFor(tester, find.text('Crea un PIN'));
    await enterPin(tester, '1234');
    await waitFor(tester, find.text('Ripeti il PIN'));
    await enterPin(tester, '1234');
    await waitFor(tester, find.text('Copia codice'));
    await tap(tester, find.text('Copia codice'));
    await tap(tester, find.text('Ho salvato il codice'));
    await waitFor(tester, find.text('Ripristina un backup'));
    await addFolder(tester, 'Lavoro');
    final work = (await tester.runAsync(vault.folders))!.single;
    await tester.runAsync(
      () => vault.addEntries([
        (
          siteName: 'Google',
          username: 'mario',
          password: 'segreta',
          note: null,
        ),
      ], work.id),
    );

    await tap(tester, find.byTooltip('Impostazioni'));
    await tap(tester, find.text('Crea un backup'));
    await tester.tap(find.text('Scegli dove salvarlo'));
    for (var i = 0; i < 20 && file == null; i++) {
      await settle(tester);
    }
    // Più di 30 secondi nel selettore non bloccano l'app.
    await leaveFor(tester, const Duration(minutes: 2));
    saved.complete(true);
    await waitFor(tester, find.text('Backup salvato'));
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await settle(tester);
    expect(auth.status, AuthStatus.unlocked);

    await tester.runAsync(() => vault.deleteFolder(work.id));
    await tap(tester, find.text('Ripristina un backup'));
    await waitFor(tester, find.textContaining('non è un backup'));
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await settle(tester);
    toOpen = file;
    await tap(tester, find.text('Ripristina un backup'));
    await waitFor(tester, find.text('Ripristina'));
    await tester.enterText(find.byType(TextField), '0' * 24);
    await tester.pump();
    await tester.tap(find.text('Ripristina'));
    await waitFor(tester, find.textContaining('Codice errato'));
    await tester.enterText(find.byType(TextField), code!);
    await tester.pump();
    await tester.tap(find.text('Ripristina'));
    await waitFor(tester, find.text('Ripristinati: 1 password'));
    await tap(tester, find.byType(BackButton));
    await waitFor(tester, find.text('1 password'));
  });

  testWidgets('tre PIN errati bloccano il tastierino', (tester) async {
    await start(tester);
    await setup(tester);
    await waitFor(tester, find.text('Inizia da una cartella'));
    auth.lock();
    await waitFor(tester, find.text('Inserisci il PIN'));
    for (var i = 0; i < 3; i++) {
      await enterPin(tester, '9999');
      await waitFor(
        tester,
        find.textContaining(i < 2 ? 'PIN errato' : 'Troppi tentativi'),
      );
    }
    await enterPin(tester, '1234');
    await settle(tester);
    expect(auth.status, AuthStatus.locked);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('tema dal dispositivo o scelto, e cambio PIN', (tester) async {
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await start(tester);
    await setup(tester);
    await waitFor(tester, find.text('Inizia da una cartella'));
    await tap(tester, find.byTooltip('Impostazioni'));
    Brightness brightness() =>
        Theme.of(tester.element(find.text('Scuro'))).brightness;

    expect(brightness(), Brightness.light);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await settle(tester);
    expect(brightness(), Brightness.dark);
    await tap(tester, find.text('Chiaro'));
    expect(brightness(), Brightness.light);
    expect(store.data['app_theme'], 'light');

    await tap(tester, find.text('Cambia PIN'));
    for (final pin in ['1234', '5678', '5678']) {
      await enterPin(tester, pin);
      await tester.pump();
    }
    await waitFor(tester, find.text('PIN cambiato'));
    expect(await tester.runAsync(() => auth.unlock('5678')), isTrue);
  });
}
