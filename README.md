# SecureVault (Flutter)

Password e note offline, protette da PIN o biometria.

```
flutter run                  # avvio in debug
flutter test                 # test
flutter build apk --release  # APK
python tool/make_icons.py    # rigenera l'icona (richiede Pillow)
```

## Struttura

- `lib/core`: costanti, cifratura, lettura delle password incollate, tema
- `lib/data`: database SQLite e archivio sicuro (Keystore / Keychain)
- `lib/state`: PIN, biometria, blocco per tentativi errati, tema, appunti
- `lib/screens`, `lib/widgets`: interfaccia
- `android/.../BiometricVault.kt`, `SensitiveClipboard.kt`: parti native Android

## Più password insieme

Conta la posizione delle righe:

```
sito
username o email
password
nota, anche
su più righe

sito successivo
```

Username e password mancanti si indicano con una riga vuota; la nota è
facoltativa e finisce alla prima riga vuota. Gli spazi a inizio e fine riga
vengono tolti.

## Sicurezza

- Password, note delle password e note (titolo compreso) sono cifrate con AES-256-CBC usando una
  master key casuale. Nomi dei siti, username e nomi delle cartelle non sono
  cifrati.
- La master key è cifrata con una chiave derivata dal PIN (PBKDF2-SHA256,
  10.000 iterazioni) e in chiaro resta solo in memoria.
- Con la biometria attiva ne esiste una seconda copia, cifrata con una chiave
  del Keystore utilizzabile solo dopo il riconoscimento. Se si registra una
  nuova impronta decade, e serve di nuovo il PIN.
- Il codice di recupero (120 bit casuali) cifra un'altra copia della master key.
  Il codice non viene salvato. Con il codice o con la biometria si può scegliere
  un nuovo PIN; senza nessuno dei due i dati non si possono aprire.
- L'app si blocca dopo 30 secondi in background e, dopo 3 PIN errati, per tempi
  crescenti da 30 secondi a 15 minuti.
- Una password copiata sparisce dagli appunti dopo 30 secondi.
- Su Android screenshot e anteprima nelle app recenti sono disabilitati. Su iOS
  questa protezione non c'è ancora.

## Backup

Impostazioni → Backup crea un file `.backup` cifrato con AES-256 e controllato
con HMAC-SHA256, da salvare con il selettore di sistema. I servizi cloud sono
esclusi dalla scelta e l'app non invia dati a nessuno. Il file si
apre solo con il codice di recupero attivo quando è stato creato. Il ripristino
aggiunge ciò che manca e non sovrascrive nulla. Per ora solo su Android.

Le copie automatiche di Android (cloud e passaggio fra telefoni) sono
disattivate.

## Aggiornamenti

Impostazioni → Aggiorna app cerca l'ultima release di questa repository e la
scarica direttamente nell'installatore di Android, senza salvare l'APK. È
l'unico uso di internet, solo quando si tocca il tasto. L'APK deve avere
l'impronta SHA-256 indicata da GitHub e la stessa firma dell'app installata;
Android chiede conferma prima di installare.

Ogni release deve avere un tag come `v1.4.0`, uguale alla versione in
`pubspec.yaml`, e un solo APK allegato.

## Firma

La build release usa la chiave indicata in `android/key.properties`, che non è in
git:

```
storeFile=percorso/della/chiave.jks
storePassword=...
keyAlias=securevault
keyPassword=...
```

Senza questo file l'APK release non viene firmato e non si può installare.
