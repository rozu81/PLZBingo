# Datenquellen und Nutzungsbedingungen

Stand der Prüfung: 28.12.2026. PLZBingo ist ein unabhängiges Hobbyprojekt und kein offizielles Angebot der hier genannten Organisationen. Die Datenquellen, ihre Nutzungsbedingungen und ihre Verfügbarkeit können sich ändern.

Die Lizenz für den eigenen Programmcode gilt **nicht** für die nachfolgend aufgeführten Drittdaten. Die eingebundenen und mitgelieferten Daten bleiben den jeweiligen Bedingungen ihrer Anbieter unterstellt.

## 1. PLZ, Ortschaften, Gebietsgrenzen und Karten

**Quelle: Bundesamt für Landestopografie swisstopo (©swisstopo).**

- [Amtliches Ortschaftenverzeichnis mit Postleitzahl und Perimeter](https://www.swisstopo.admin.ch/de/amtliches-ortschaftenverzeichnis)
- [Datensatz / Download im STAC-Katalog](https://data.geo.admin.ch/api/stac/v1/collections/ch.swisstopo-vd.ortschaftenverzeichnis_plz/items/ortschaftenverzeichnis_plz)
- [Nutzungsbedingungen für kostenlose Geodaten und Geodienste (OGD)](https://www.swisstopo.admin.ch/de/nutzungsbedingungen-kostenlose-geodaten-und-geodienste)
- [Hinweise zur Quellenangabe](https://www.swisstopo.admin.ch/de/quellenangabe-ogd-swisstopo)

Die Dateien `assets/plzDE.csv` und `assets/areas.bin` enthalten die PLZ-Liste und daraus aufbereitete Gebietsgrenzen mit Datenstand 01.12.2026: 3'190 vierstellige PLZ und 4'073 Kombinationen von PLZ und Ort. Die Gebietsgrenzen wurden für die App je PLZ zusammengefasst und in ein kompaktes Binärformat umgewandelt. Der Kartenhintergrund ist die farbige Landeskarte von swisstopo (`ch.swisstopo.pixelkarte-farbe`, WMTS).

Die OGD-Bedingungen gestatten auch Anpassung und Weitergabe der Daten sowie kommerzielle Nutzung. Eine Quellenangabe ist obligatorisch. Die offizielle Empfehlung für dynamische Karten ist ein Hinweis unmittelbar neben den Daten. Die App führt die Quellen daher sowohl im Info-Bereich als auch am Kartenrand auf.

Online-Aufrufe erfolgen bei Bedarf über `data.geo.admin.ch` (PLZ-Listen-Aktualisierung), `api3.geo.admin.ch` (Gebietsabfragen bzw. ergänzende Ortsabfragen) und `wmts.geo.admin.ch` (Kartenkacheln). Für diese Dienste gelten zusätzlich die [Nutzungsbedingungen der Bundes Geodaten-Infrastruktur (BGDI)](https://www.geo.admin.ch/de/allgemeine-nutzungsbedingungen-bgdi), insbesondere Fair Use, Quellenangaben, etwaige Aktualisierungsvorgaben der Datensätze und die Möglichkeit einer Einschränkung bei übermässiger Nutzung. Keine automatisierte Massenabfrage; für Datensätze im Offline-Format ist der Downloadservice zu verwenden.

## 2. Haltestellen

**Quelle: Bundesamt für Verkehr (BAV), Haltestellen des öffentlichen Verkehrs (GeoIV-ID 98.2).**

- [Produktbeschreibung BAV](https://www.bav.admin.ch/de/haltestellen-des-oeffentlichen-verkehrs-geoiv-id-982)
- [Datensatz / Download im STAC-Katalog](https://data.geo.admin.ch/api/stac/v1/collections/ch.bav.haltestellen-oev/items/haltestellen-oev)
- [Nutzungsbedingungen opendata.swiss](https://opendata.swiss/de/terms-of-use)
- [Datensatz im Registry of Open Data, verwaltet vom Swiss Geoportal](https://registry.opendata.aws/schweizer-haltestellen-oev/)

`assets/stations.json.gz` enthält eine für die App aufbereitete Auswahl aus dem amtlichen Haltestellendatensatz mit Datenstand 27.12.2026 (27'462 Haltestellen). Sie dient der lokalen Suche nach Haltestellen innerhalb einer PLZ und enthält keine Fahrpläne. Die vom Swiss Geoportal verwaltete Registry listet die Erlaubnis zur kommerziellen und nichtkommerziellen Nutzung unter Angabe des Datensatztitels und des BAV. Die BAV-Seite verweist zudem auf die allgemeinen Nutzungsbedingungen von opendata.swiss. Der aktuelle opendata.swiss-Katalogeintrag weist allerdings kein eigenes maschinenlesbares Lizenzfeld aus. Die Titel- und Quellenangabe ist daher beizubehalten; bei Änderungen am Datensatz die aktuellen Bedingungen überprüfen.

## 3. ÖV-Fahrplan

**Quelle: [opentransportdata.swiss](https://opentransportdata.swiss/de/) via [Transport API](https://transport.opendata.ch/), betrieben von Opendata.ch.**

- [Dokumentation und Hinweise zur Abfragelast](https://transport.opendata.ch/docs.html#rate-limit)
- [Datenquellen und Lizenzen der Transport API](https://transport.opendata.ch/licenses.html)
- [Bedingungen der Open Data-Plattform Mobilität Schweiz](https://opentransportdata.swiss/en/terms-of-use/)
- [Datenschutz der Transport API](https://transport.opendata.ch/privacy.html)

Die App nutzt die öffentliche, inoffizielle Transport API unter `transport.opendata.ch/v1/`, keine direkte API der nationalen Open-Data-Plattform. Der Dienst ist für die Verwendung in Drittanwendungen vorgesehen und benötigt derzeit keinen API-Schlüssel des App-Nutzers. Für die Nutzung der zugrundeliegenden Fahrplandaten gelten ihre eigenen Bedingungen: Die Quellen-URL opentransportdata.swiss ist anzugeben; die Daten sind aktuell zu halten. Eine MIT-Lizenz für den API-Servercode ist keine MIT-Lizenz für dessen Fahrplandaten.

Die API ist ein gemeinsam genutzter Dienst. Ihre Dokumentation nennt keine fixe Abfragelimite pro Client, verlangt aber einen schonenden Umgang mit Abfragen und empfiehlt Zwischenspeicherung. Häufige identische Abfragen werden gedrosselt. PLZBingo fragt nur bei Bedarf ab und begrenzt die Anzahl der Anfragen pro Suche; temporäre Ergebnisse und laufende Abfragen werden im Arbeitsspeicher wiederverwendet. Fehler und Drosselung dürfen nicht durch automatisierte Dauerabfragen umgangen werden.

## 4. Hotels, Restaurants und Bars

**Quelle: [© OpenStreetMap-Mitwirkende](https://www.openstreetmap.org/copyright?locale=de), Open Database License (ODbL 1.0).**

- [OpenStreetMap-Hinweise zur Urheberschaft und Lizenz](https://www.openstreetmap.org/copyright?locale=de)
- [Attribution Guidelines der OpenStreetMap Foundation](https://osmfoundation.org/wiki/Licence/Attribution_Guidelines)
- [Overpass-Dienst und Betreiberbedingungen von Private.coffee](https://overpass.private.coffee/index.html)
- [Overpass-Dokumentation zum gemeinsamen Ressourcengebrauch](https://dev.overpass-api.de/overpass-doc/en/preface/commons.html)

Öffentlich eingetragene Betriebe werden über Overpass anhand des Begrenzungsrechtecks einer PLZ abgefragt. Die App ordnet die Ergebnisse dem Gebiet zu und verwendet sie für die Anzeige, nicht für den Aufbau eines mitgelieferten OSM-Datenbestands. Auch die Transport API kann für Teile ihrer Antworten OSM-Daten nutzen. Der ODbL-Hinweis ist daher sowohl im Info-Bereich als auch am Kartenrand vorhanden. Die ODbL kann bei einer künftig öffentlich verwendeten, aus OSM abgeleiteten Datenbank weitere Pflichten auslösen; sie erfasst nicht allein aufgrund der Anzeige von OSM-Inhalten den eigenen Programmcode.

Private.coffee gestattet Drittanwendungen einschliesslich kommerzieller Projekte. Die Betreiberbedingungen verlangen einen schonenden Ressourceneinsatz, nicht personalisierte Suchanfragen und die OSM-Quellenangabe. Empfohlen werden POST, ein identifizierender User-Agent mit Kontaktmöglichkeit (PLZBingo und https://github.com/rozu81/PLZBingo) sowie vorgängiger Kontakt bei grösseren Abfragevolumen. Es gibt keine Garantie für Verfügbarkeit oder Datenqualität. Nicht auf die öffentlichen Overpass-Instanzen für allgemeine Apps ausweichen, wenn sie dafür nicht vorgesehen sind.

Die öffentliche Nominatim-Instanz der OpenStreetMap Foundation (`nominatim.openstreetmap.org`) wird für diese Veröffentlichung nicht benötigt: Deren [Nutzungsrichtlinie](https://operations.osmfoundation.org/policies/nominatim/) stellt besondere Anforderungen, insbesondere an die app-weite Abfragerate, den Wechsel der Dienstinstanz ohne Software-Update und die Nutzung in automatisch generierten Anwendungen.

## 5. Pflege und Veröffentlichung

- Vor jeder neuen Version Datenstand, Quellenangaben und aktuelle Betreiberbedingungen überprüfen.
- Bei allgemeiner oder wachsender Nutzung Last beobachten. Bei Bedarf Anbieter kontaktieren oder eine geeignete eigene/vertraglich bereitgestellte Infrastruktur einsetzen.
- Keine automatisierte Serienabfrage von Fahrplänen und Betrieben für alle PLZ. Bei Fehlern die App-Nutzung ohne diese Online-Ergebnisse ermöglichen.
- Bei Vorbereitungen für eigene Datenimporte sicherstellen, dass die Quellen und Bearbeitungsschritte dokumentiert sind. Änderungen oder neue Datensätze unterliegen ihren eigenen Bedingungen.
- Keine Garantie: ÖV-Verbindungen, Betriebe, Öffnungszeiten und Gebietsangaben können fehlen, veraltet oder fehlerhaft sein.
- Hinweise zum Umgang mit Nutzerdaten: [PRIVACY.md](PRIVACY.md).
