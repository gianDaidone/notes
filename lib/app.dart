import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_quill/flutter_quill.dart'
    show FlutterQuillLocalizations;

import 'core/constants.dart';
import 'core/theme.dart';
import 'screens/home_screen.dart';
import 'screens/lock_screen.dart';
import 'screens/recovery_code_screen.dart';
import 'screens/setup_screen.dart';
import 'state/app_scope.dart';
import 'state/auth_controller.dart';
import 'state/backup_files.dart';

class SecureVaultApp extends StatefulWidget {
  const SecureVaultApp({super.key});

  @override
  State<SecureVaultApp> createState() => _SecureVaultAppState();
}

class _SecureVaultAppState extends State<SecureVaultApp>
    with WidgetsBindingObserver {
  final _navigator = GlobalKey<NavigatorState>();
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  late final AppScope _scope = AppScope.of(context);
  DateTime? _backgroundSince;
  Duration _lockAfter = autoLockAfter;
  late AuthStatus _lastStatus = _scope.auth.status;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scope.auth
      ..addListener(_onAuthChanged)
      ..init();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scope.auth.removeListener(_onAuthChanged);
    super.dispose();
  }

  /// Blocco automatico dopo 30 secondi in background. Il tempo conta solo se
  /// l'app è sbloccata e non più visibile: la richiesta dell'impronta la rende
  /// inattiva, ma la lascia sullo schermo.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden && _scope.auth.shouldAutoLock) {
      _backgroundSince ??= clock.now();
      _lockAfter = BackupFiles.isPicking ? autoLockWhilePicking : autoLockAfter;
    }
    if (state != AppLifecycleState.resumed) return;
    final since = _backgroundSince;
    _backgroundSince = null;
    if (since != null && clock.now().difference(since) >= _lockAfter) {
      _scope.auth.lock();
    }
  }

  /// Al blocco chiude ogni schermata e finestra aperta, così sotto resta solo
  /// la schermata del PIN.
  void _onAuthChanged() {
    final status = _scope.auth.status;
    if (status == _lastStatus) return;
    _lastStatus = status;
    if (status == AuthStatus.locked) {
      _navigator.currentState?.popUntil((route) => route.isFirst);
      _messenger.currentState?.clearSnackBars();
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: _scope.theme,
    builder: (context, mode, _) => MaterialApp(
      title: 'SecureVault',
      debugShowCheckedModeBanner: false,
      navigatorKey: _navigator,
      scaffoldMessengerKey: _messenger,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: mode,
      locale: const Locale('it'),
      supportedLocales: const [Locale('it')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        FlutterQuillLocalizations.delegate,
      ],
      builder: (context, child) {
        final dark = Theme.of(context).brightness == Brightness.dark;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
              .copyWith(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: Colors.transparent,
              ),
          child: child!,
        );
      },
      home: ListenableBuilder(
        listenable: _scope.auth,
        builder: (context, _) => switch (_scope.auth.status) {
          AuthStatus.loading => const Scaffold(),
          AuthStatus.firstLaunch => const SetupScreen(),
          AuthStatus.showRecoveryCode => RecoveryCodeScreen(
            onSaved: _scope.auth.continueSetup,
          ),
          AuthStatus.offerBiometrics => const BiometricOfferScreen(),
          AuthStatus.locked => const LockScreen(),
          AuthStatus.unlocked => const HomeScreen(),
          AuthStatus.storageError => const _StorageErrorScreen(),
        },
      ),
    ),
  );
}

class _StorageErrorScreen extends StatelessWidget {
  const _StorageErrorScreen();

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Archivio non leggibile',
              textAlign: TextAlign.center,
              style: context.text.headlineSmall,
            ),
            const SizedBox(height: 8),
            Text(
              "L'archivio sicuro del dispositivo non risponde. I tuoi dati non "
              'sono stati modificati.',
              textAlign: TextAlign.center,
              style: context.text.bodyLarge,
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: AppScope.of(context).auth.init,
              child: const Text('Riprova'),
            ),
          ],
        ),
      ),
    ),
  );
}
