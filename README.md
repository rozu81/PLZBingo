# PLZBingo für Android

**PLZBingo** ist ein kostenloses Android-Spiel von Roger Züst (Rozu Apps). Lass den Zufall entscheiden, welche Postleitzahl der Schweiz oder Liechtensteins du als Nächstes erkundest. Plane deine Anreise mit dem öffentlichen Verkehr und entdecke Hotels, Restaurants und Bars in der gezogenen Region.

## Download

Die offizielle Android-APK wird unter **[GitHub Releases](https://github.com/rozu81/PLZBingo/releases)** veröffentlicht. Lade dort die Datei `PLZBingo-v1.0.0.apk` herunter und öffne sie auf Android. Android kann die Freigabe für die Installation aus dieser Quelle verlangen. Lade die App nur aus dem offiziellen Projekt herunter.

- Android 7 oder neuer (vorbehaltlich der Geräte-Kompatibilität).
- Kein Benutzerkonto und keine Werbung.
- Die Ziehung funktioniert auch ohne Internet; ÖV, Betriebe und Kartenhintergrund benötigen Internet.

## So spielst du

1. Tippe oben auf den Startort, um die Abfahrtshaltestelle zu ändern. Die Voreinstellung ist Baden.
2. Tippe auf **Nächste PLZ**. Alle vierstelligen PLZ haben bei jeder Ziehung die gleiche Chance. Eine PLZ kann sofort wieder erscheinen. Der jüngste Treffer steht rot hinterlegt ganz oben.
3. Tippe auf eine Zeile. Bei vielen Ortschaften öffnet der Pfeil neben dem Namen die vollständige Liste der Orte und Gemeinden.
4. Oben rechts öffnet **Karte** die PLZ-Grenze. Der Zug führt zum Ausstieg, das Rahmensymbol zum ganzen Gebiet. Der Standortknopf fragt erst bei Bedarf nach der Berechtigung. Die Ortsbestimmung endet beim Schliessen der Karte oder beim Wechsel in den Hintergrund.
5. Öffne Hotels, Restaurants oder Bars. Bei einem geprüften Ausstieg steht der nächstgelegene Betrieb zuerst. Die Entfernungen sind Luftlinien. Tippe auf einen Betrieb für Kontaktdaten und Kartenansicht. Auf der Karte lassen sich die Kategorien einzeln ausblenden.

## Daten und Grenzen der Suche

- Der Spielverlauf und die Anzahl Ziehungen liegen nur im Arbeitsspeicher. Beim Wechsel in eine andere App kann die laufende Partie erhalten bleiben. Ein Neustart nach Beenden des Prozesses beginnt wieder bei null.
- Die App merkt sich den Startort. Die Ziehung selbst funktioniert offline und löst keine Online-Suche aus. Beim Öffnen der Details fragt die App Fahrplan und Betriebe getrennt ab. Die Karte benötigt für den Hintergrund Internet. Standorte und Fahrpläne werden nicht dauerhaft gespeichert.
- Die Fahrplansuche prüft die letzte angefahrene Haltestelle vor einem eventuellen Fussweg. Sie vergleicht eine begrenzte Auswahl passender Ziele nach frühester Ankunft, dann nach weniger Umstiegen und kürzerer Fahrzeit. Unter Umständen existiert eine schnellere Verbindung zu einer anderen Haltestelle. Liegt ein Ausstieg nachweislich ausserhalb der gezogenen PLZ, wird er verworfen. Fehlen Grenz- oder Koordinatendaten, erscheint ein Hinweis. Ein Tipp auf den Rundpfeil in der ÖV-Karte aktualisiert die Verbindung.
- Der Rundpfeil unter dem Info-Symbol prüft die amtliche PLZ-Liste. Die App speichert geprüfte neue Versionen lokal. Bei einem Fehler bleibt die bisherige Liste verfügbar. Nach einem Wechsel der Version werden benötigte Grenzen beim ersten Öffnen online geladen und im App-Cache zwischengespeichert. Die mitgelieferten Haltestellen bleiben auf dem unten genannten Stand.
- Einträge und Öffnungszeiten können fehlen oder veraltet sein. Bei Gebäuden mit Flächengeometrie dient der von der Datenquelle gelieferte Mittelpunkt zur Zuordnung. Die GPS-Genauigkeit ist vor allem nahe einer Grenze zu beachten.

## Mitwirken und selbst bauen

Das Repository enthält die App, das App-Symbol, die PLZ-Liste, aufbereitete Gebietsgrenzen, ein Haltestellenverzeichnis und Tests. Für eigene Builds wird Flutter mit der Android-Toolchain benötigt. Siehe [RELEASE.md](RELEASE.md) für Windows-Befehle, SDK-Versionen und die signierte APK für Entwickler.

Fehler und Verbesserungsvorschläge können als [GitHub-Issue](https://github.com/rozu81/PLZBingo/issues) gemeldet werden. Bitte keine persönlichen Adressen, Standortdaten oder andere private Inhalte öffentlich posten.

## Rechtliches

- [Datenschutz](PRIVACY.md) · Kontakt: [roger_zuest@hotmail.com](mailto:roger_zuest@hotmail.com)
- [Datenquellen und Nutzungsbedingungen](DATA_SOURCES.md)
- [Drittsoftware](THIRD_PARTY_NOTICES.md)
- [Lizenz für den eigenen Code](LICENSE) (MIT; Drittdaten und Drittsoftware behalten ihre jeweiligen Lizenzen).
- [Versionsverlauf](CHANGELOG.md)

PLZBingo ist ein unabhängiges Hobbyprojekt. Es besteht keine institutionelle Verbindung zu den genannten Datenanbietern. Die Angaben zu Fahrplänen, Betrieben und Gebieten können unvollständig oder fehlerhaft sein.

## Datenquellen

- [swisstopo, amtliches Ortschaftenverzeichnis](https://www.swisstopo.admin.ch/de/amtliches-ortschaftenverzeichnis) und [Verzeichnis der Datensätze](https://data.geo.admin.ch/api/stac/v1/collections/ch.swisstopo-vd.ortschaftenverzeichnis_plz/items/ortschaftenverzeichnis_plz), Stand 01.12.2026. Die Startliste umfasst 3’190 PLZ und 4’073 Kombinationen aus PLZ und Ort. Das Gebiet jeder PLZ vereinigt ihre Teilflächen, einschliesslich Aussparungen. Kartenhintergrund © swisstopo.
- [Bundesamt für Verkehr, Haltestellen des öffentlichen Verkehrs](https://data.geo.admin.ch/api/stac/v1/collections/ch.bav.haltestellen-oev/items/haltestellen-oev), Stand 27.12.2026. Das lokale Verzeichnis enthält 27’462 Haltestellen.
- [Transport API](https://transport.opendata.ch/) und [opentransportdata.swiss](https://opentransportdata.swiss/de/) für die Fahrplanabfragen.
- [© OpenStreetMap-Mitwirkende, ODbL](https://www.openstreetmap.org/copyright?locale=de) für Betriebe über Overpass (Private.coffee). Ergänzende Orts- und Gebietsabfragen über [geo.admin.ch](https://www.geo.admin.ch/).

Die Tests unter `test` verwenden lokale Daten, simulierte Netzwerkantworten und simulierte Standortdaten. Die App benötigt keinen privaten API-Schlüssel.

