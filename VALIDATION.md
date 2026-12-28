# Prüfung des Release-Kandidaten 1.0.0

28.12.2026 · Flutter 3.50.4 · Dart 3.14.4

- Abhängigkeiten aus dem mitgelieferten Lockfile aufgelöst, Hashes der zusätzlich geladenen Paketarchive geprüft.
- `dart analyze`: keine Beanstandungen.
- `flutter test --no-pub`: 36 Tests erfolgreich (einschliesslich Zufallsziehung, Datenschutzverhalten der Spielhistorie, PLZ-Katalog, Gebiete, Karten, ÖV, Betriebe und neue Abfrage-Tests).
- Android-XML syntaktisch geprüft; Gradle-Wrapper und Distributions-Checksumme kontrolliert.
- Die Git-Ignore-Regeln schliessen private Schlüssel, Signaturkonfiguration, APKs und Build-Artefakte aus.

Noch offen vor der Veröffentlichung: tatsächlicher Android-Release-Build mit dem privaten Schlüssel des Entwicklers, Prüfung der APK-Signatur und der Drittsoftware-Hinweise, Test auf einem realen Android-Gerät einschliesslich externer Dienste und Zustimmung zur MIT-Lizenz. Details in [RELEASE.md](RELEASE.md).

Die automatische Test-Suite verwendet lokale und simulierte Daten. Sie stellt keine Garantie dafür dar, dass externe Dienste jederzeit erreichbar sind.
