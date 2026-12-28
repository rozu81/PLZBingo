# Android-Release auf GitHub

Version **1.0.0 (Build 3)**, Git-Tag `v1.0.0`, Android-Paketname `ch.plzbingo.plzbingo`.

## 1. Lokale Voraussetzungen (Windows)

Der Vorgänger wurde mit Flutter **3.50.4**, Dart 3.14.4 und **JDK 21** erfolgreich gebaut. Die Projektumgebung erlaubt Flutter ab 3.47. Bei der bisher installierten Version 3.47.9 empfiehlt sich vor dem Release das Upgrade auf die getestete Version 3.50.4. Bei einem anderen SDK bitte Tests und APK-Build erneut ausführen.

Falls Android Studio standardmässig Java 25 verwendet, kann Flutter stattdessen ein lokal installiertes JDK 21 nutzen. Installiere dazu bei Bedarf ein vollständiges JDK 21, z.B. [Eclipse Temurin](https://adoptium.net/temurin/releases/?version=21).

```powershell
flutter channel stable
flutter upgrade
flutter config --jdk-dir="C:\Pfad\zum\installierten\JDK-21"
flutter doctor -v
```

Den JDK-Pfad durch den tatsächlichen Installationspfad ersetzen. Für einen exakt reproduzierbaren Build ist Flutter 3.50.4 auch im [Flutter SDK-Archiv](https://docs.flutter.dev/install/archive) verfügbar. Installiere die von Flutter/Gradle verlangten Android-SDK-Plattformen, Build-Tools und NDK-Versionen über den SDK Manager von Android Studio. Für eine reine Android-App ist Visual Studio nicht notwendig.

## 2. Den vorhandenen Schlüssel verwenden

Der bestehende Schlüssel `rozu-apps.jks` mit Alias `rozu` bleibt **ausserhalb des Projektordners** (z. B. unter `C:\Users\Roger\rozu-apps.jks`). Es wird kein weiterer Schlüssel erzeugt.

Öffne PowerShell im Projektordner (dort liegt `pubspec.yaml`):

```powershell
Copy-Item android\key.properties.example android\key.properties
notepad android\key.properties
```

Trage dort deine bestehenden Passwörter ein:

```properties
storeFile=C:/Users/Roger/rozu-apps.jks
storeType=JKS
keyAlias=rozu
storePassword=
keyPassword=
```

Verwende die Passwörter, die du beim Erstellen des Keystores vergeben hast. Falls beide gleich sind, trage sie in beiden Feldern ein. Der Dateipfad verwendet Schrägstriche (`/`), da Backslashes in Java-Properties-Dateien als Escape-Zeichen gelten. Falls das Passwort selbst Backslashes enthält, verdopple jeden Backslash. Bei nicht-lateinischen Zeichen sind ggf. Java-Unicode-Escapes erforderlich. Speichere die Datei ohne UTF-8-BOM.

**Wichtig:** `android/key.properties`, die JKS-Datei und die Passwörter sind privat. Bewahre einen geschützten, getrennten Backup des Keystores und die Passwörter sicher auf. Niemals in GitHub, einen öffentlichen Cloud-Ordner oder den Chat hochladen. Das Beispiel enthält absichtlich keine Passwörter. Die echten Dateien werden von Git ignoriert; kontrolliere dies trotzdem vor dem Commit.

## 3. Prüfen und bauen

Der vorbereitete 1.0.0-Quellcode wurde mit Flutter 3.50.4 und Dart 3.14.4 geprüft: Lockfile-Auflösung erfolgreich, Dart-Analyse ohne Befund und 36 automatisierte Tests erfolgreich. Die Android-Release-Signatur und die Installation auf einem realen Gerät müssen mit dem eigenen Schlüssel lokal geprüft werden.

```powershell
flutter pub get --enforce-lockfile
flutter analyze
flutter test
flutter build apk --release --target-platform android-arm,android-arm64,android-x64
```

Das Ergebnis liegt unter `build\app\outputs\flutter-apk\app-release.apk`. Der Release-Build bricht ohne gültige lokale Signaturkonfiguration ab. Debug-Builds und Tests benötigen den privaten Schlüssel nicht.

Die APK ist für die drei von Flutter unterstützten Android-Architekturen vorgesehen; sie benötigt weder Play Store noch Google Play App Signing.

## 4. Signatur und Integrität prüfen

Vergleiche den SHA-256-Fingerabdruck des Keystore-Zertifikats mit dem Zertifikat der APK (Doppelpunkte und Gross-/Kleinschreibung der Hex-Zeichen spielen keine Rolle). Die Ausgabe darf öffentlich sein, der private Schlüssel nicht.

```powershell
& "C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe" -list -v -keystore "$env:USERPROFILE\rozu-apps.jks" -alias rozu
& "$env:LOCALAPPDATA\Android\sdk\build-tools\36.0.0\apksigner.bat" verify --verbose --print-certs "build\app\outputs\flutter-apk\app-release.apk"
```

Passe den Pfad zu den Build-Tools bei Bedarf an die installierte Version an. Wenn `apksigner` einen Fehler meldet oder der SHA-256-Zertifikatfingerabdruck nicht mit deinem Release-Schlüssel übereinstimmt, veröffentliche die APK nicht.

```powershell
Copy-Item "build\app\outputs\flutter-apk\app-release.apk" "PLZBingo-v1.0.0.apk"
(Get-FileHash "PLZBingo-v1.0.0.apk" -Algorithm SHA256).Hash.ToLower()
```

Der zweite SHA-256-Wert ist der Hash der APK-Datei, nicht des Zertifikats. Er ändert sich bei einem neuen Build möglicherweise. Diesen Wert in die Release-Notizen aufnehmen, damit Nutzer die heruntergeladene Datei damit vergleichen können.

## 5. Auf dem eigenen Telefon testen

- Frische Installation, App öffnen, mehrere PLZ ziehen.
- Fahrplan, Karte, Standortfreigabe und die Suche nach Gaststätten testen.
- Offlinebetrieb und verweigerte Standortberechtigung prüfen.
- Frisch starten: Der Spielverlauf soll leer sein.
- Falls die bisherige Test-App dieselbe Paketkennung, aber einen anderen Signaturschlüssel hat, muss sie vor dieser ersten Installation entfernt werden (lokale Einstellungen gehen verloren).
- Alle folgenden offiziellen Releases mit demselben Signaturschlüssel und derselben Paketkennung bauen und die Buildnummer in `pubspec.yaml` jeweils erhöhen.

## 6. GitHub

Erst die Datenbedingungen in [DATA_SOURCES.md](DATA_SOURCES.md) prüfen und offene Punkte klären. Als letzter Schritt die Drittsoftware-Hinweise in der tatsächlich gebauten APK prüfen (siehe [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)). Die öffentliche E-Mail-Adresse steht in [PRIVACY.md](PRIVACY.md). Die Nutzung der MIT-Lizenz für den eigenen Code ist durch den Herausgeber vor dem ersten öffentlichen Commit zu bestätigen.

1. Ein leeres Repository namens `PLZBingo` anlegen; für die öffentliche Freigabe unter [rozu81/PLZBingo](https://github.com/rozu81/PLZBingo). Die Sichtbarkeit ist deine Entscheidung. Lies vor der Veröffentlichung auch die Projektlizenz und die Datenschutzhinweise.
2. Nur den Quellcode samt Assets, Wrapper, Lockfile, Dokumentation und Tests committen, keine APK oder privaten Schlüssel. Kontrolliere vor dem ersten Commit mit `git status` und `git diff --cached --name-only`, welche Dateien enthalten sind.
3. Den Commit, der exakt zur getesteten APK gehört, nach GitHub pushen. GitHub Actions führt nach dem Push automatisch die Code-Analyse und Tests aus, ohne den privaten Schlüssel zu benötigen.
4. Im Repository unter **Releases > Draft a new release** den Tag `v1.0.0` auf dem passenden Commit erstellen.
5. Als Release-Titel `PLZBingo v1.0.0` wählen. Die APK `PLZBingo-v1.0.0.apk` als Release-Asset anhängen und ihren SHA-256-Dateihash in die Release-Notizen kopieren.
6. Die gemeinsam getestete Fassung veröffentlichen. Danach den Release-Link auf dem Android-Telefon testen.

Referenzen: [Flutter – Android-Release](https://docs.flutter.dev/deployment/android), [Android – apksigner](https://developer.android.com/tools/apksigner), [GitHub Releases](https://docs.github.com/en/repositories/releasing-projects-on-github/managing-releases-in-a-repository).

### Git-Befehle (optional)

Wenn du ein leeres Repository wie in Schritt 6 angelegt hast, kannst du die
Quellen alternativ mit Git über PowerShell hochladen. Führe die Befehle im
Projektordner aus. Kontrolliere insbesondere die gestagten Dateien, bevor du
den Commit und Push durchführst.

```powershell
git init -b main
git add .
git status
git diff --cached --name-only
```

Wenn alles stimmt:

```powershell
git commit -m "Prepare PLZBingo v1.0.0"
git remote add origin https://github.com/rozu81/PLZBingo.git
git push -u origin main
```

Die Tag-Auswahl und den Upload der APK kannst du danach direkt auf GitHub im
Browser erledigen. Der erste öffentliche Commit unterliegt der MIT-Lizenz;
prüfe deshalb vor diesem Schritt die Datei LICENSE.
