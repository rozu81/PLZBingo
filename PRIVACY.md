# Datenschutz – PLZBingo

Stand: 28. Dezember 2026 · Version 1.0.0

PLZBingo ist eine Android-App von Roger Züst (Rozu Apps, privates Hobbyprojekt in der Schweiz). Sie benötigt kein Benutzerkonto. Die App enthält keine Werbung, keine eigenen Analyse- oder Trackingfunktionen und keinen eigenen Server, an den Nutzungsdaten gesendet werden. Für bestimmte Funktionen stellt sie direkte Internetanfragen an externe Dienste.

## Welche Daten bleiben auf dem Gerät?

- **Startort:** Die eingegebene Abfahrtshaltestelle bleibt als lokale Einstellung gespeichert, bis sie geändert oder die App-Daten gelöscht werden. Gib bitte eine Haltestelle statt einer Privatadresse oder anderer persönlicher Daten ein.
- **Spielverlauf:** Die gezogenen Postleitzahlen, deren Reihenfolge und die Anzahl Ziehungen bleiben nur im Arbeitsspeicher. Die Ziehung funktioniert offline. Nach Beendigung des App-Prozesses beginnt eine neue Partie.
- **Datenbestand:** Die amtliche PLZ-Liste ist mitgeliefert. Auf Wunsch kann sie aktualisiert werden; die geprüfte neue Liste wird lokal gespeichert. PLZ-Gebietsgrenzen werden bei Bedarf nachgeladen und pro PLZ in einem lokalen Cache gespeichert. Aus diesem Cache können nachgeladene Gebiete abgeleitet werden; er enthält keine Aufzeichnung der Spielreihenfolge.
- **Fahrplan und Betriebe:** Fahrplanauskünfte, Betriebseinträge und Ortsabfragen werden während der App-Nutzung im Arbeitsspeicher zwischengespeichert. Die App erstellt daraus keine dauerhafte Suchhistorie. Ein dauerhafter Kartenausschnitt-Cache ist deaktiviert. Android-App-Backups und Gerätetransfers der App-Daten sind in der Konfiguration ausgeschlossen.

## Standort

Die App benötigt den Gerätestandort nur, wenn du in der Karte ausdrücklich die Standortfunktion einschaltest und Android die nötige Berechtigung erteilt. Der Standort wird für die Anzeige auf der Karte und die Prüfung der PLZ-Grenze verwendet. PLZBingo speichert keine GPS-Verläufe und sendet die gemessenen Standortkoordinaten nicht als solche an einen Suchdienst.

Beim ersten Standortempfang zentriert die App die Karte auf die empfangene Position. Die daraufhin angeforderten Kartenkacheln lassen Rückschlüsse auf den dargestellten Bereich und damit möglicherweise auf deinen Standort zu (siehe unten). Die Gerätestandortbestimmung endet beim Ausschalten der Funktion, Schliessen der Karte oder Wechsel der App in den Hintergrund. Sie kann in den Android-App-Einstellungen jederzeit entzogen werden. Für die Standortbestimmung durch das Betriebssystem gelten auch dessen eigene Datenschutz- und Diensteinstellungen.

## Internetanfragen und externe Dienste

Bei den folgenden Anfragen werden die IP-Adresse und technische Verbindungsdaten des Geräts dem jeweiligen Dienst zur Kenntnis gebracht. Die Anfragen erfolgen über HTTPS. PLZBingo übermittelt die für die jeweilige Funktion erforderlichen Abfragedaten direkt an den jeweiligen externen Dienst. Die Veröffentlichung der App erfolgt unabhängig von diesen Abfragen.

| Dienst | Zweck und übermittelte Abfragedaten |
| --- | --- |
| [geo.admin.ch](https://www.geo.admin.ch/) / swisstopo (Schweizer Bundesverwaltung) | Kartenkacheln für den sichtbaren Gebietsausschnitt und die Zoomstufe (Kachelkoordinaten); PLZ bei Bedarf für Gebietsgrenzen und Ortsabfragen; Versionsprüfung und Herunterladen der amtlichen PLZ-Liste nur auf Wunsch. Endpunkte: `wmts.geo.admin.ch`, `api3.geo.admin.ch`, `data.geo.admin.ch`. |
| [Transport API](https://transport.opendata.ch/) (Schweiz) | Fahrplanauskünfte über den gewählten Startort sowie den Zielort, Haltestellen bzw. Koordinaten im Zielgebiet; die optionale GPS-Position wird dafür nicht verwendet. |
| [Overpass von Private.coffee](https://overpass.private.coffee/) (Österreich) | Suche nach Hotels, Restaurants und Bars in der gewählten PLZ anhand eines geografischen Suchbereichs und der gewünschten Betriebskategorien. Der Startort und gemessene GPS-Standort sind nicht Teil dieser Abfrage. Die Suchanfrage wird im Body einer POST-Anfrage gesendet. |

Der Entwickler betreibt diese Dienste nicht. Die jeweiligen Anbieter verarbeiten und speichern Daten unter eigenen Bedingungen:

- Für die Bundesgeodienste gelten die [rechtlichen Hinweise von swisstopo](https://www.swisstopo.admin.ch/de/rechtliches) sowie die [Nutzungsbedingungen der BGDI](https://www.geo.admin.ch/de/allgemeine-nutzungsbedingungen-bgdi). PLZBingo kennt nicht sämtliche Protokollierungs-, Aufbewahrungs- und Hostingdetails der Geodienste.
- Die [Datenschutzhinweise der Transport API](https://transport.opendata.ch/privacy.html) beschreiben eine Speicherung von IP-Adresse, Abfragezeit, vollständiger Anfrage-URL mit Parametern, Antwortstatus und User-Agent für 30 Tage. Auf Anfrage beruhende Verbindungs- und Abfahrtssuchtexte werden für 35 Tage in öffentlichen Statistiken aufgeführt, ohne Verknüpfung zur anfragenden Person; Koordinaten sind laut Anbieter nicht Teil der Statistik. Die API verwendet nach eigener Auskunft keine Konten, Cookies oder Tracking und wird in der Schweiz betrieben.
- Laut den [Datenschutzhinweisen des Overpass-Betreibers](https://overpass.private.coffee/) können gekürzte IP-Adressen, Anfragedatum und -zeit, HTTP-Version, Methode, Endpunkt sowie gegebenenfalls Referrer und User-Agent für bis zu 48 Stunden protokolliert werden. Nach Angaben des Anbieters werden GET-Parameter nicht protokolliert. Der Dienst erhält für die Ausführung der Abfrage den geografischen Suchbereich. [Private.coffee](https://private.coffee/privacy.html) betreibt seine öffentlich zugänglichen Webserver in Österreich.

## Externe Links

Öffnest du einen Quellenlink oder eine Website oder Telefonnummer eines Betriebes, übernimmt die dafür gewählte Browser- bzw. Telefon-App. Für diese Anwendungen und die Zielwebsite gelten eigene Datenschutzbedingungen. Beim Herunterladen der APK oder beim Besuch des GitHub-Projekts gelten zudem die [Datenschutzbestimmungen von GitHub](https://docs.github.com/site-policy/privacy-policies/github-general-privacy-statement).

## Einstellungen, Löschung und Kontakt

Die Standortberechtigung lässt sich in den Android-Einstellungen ändern. Über die Android-App-Informationen («Speicher und Cache») lassen sich der lokale Cache bzw. alle gespeicherten App-Daten löschen. Dadurch gehen bei vollständiger Löschung auch der gewählte Startort und die lokal aktualisierte PLZ-Liste verloren. Die App besitzt keine zentrale Benutzer- oder Verlaufsdatenbank, die beim Entwickler gelöscht werden müsste. Für Daten bei externen Diensten gelten deren jeweilige Aufbewahrungsregeln; Auskunfts- und Löschanfragen zu deren Protokolldaten können an den jeweiligen Betreiber gestellt werden.

Bei Fragen zum Datenschutz oder zur Wahrnehmung deiner Datenschutzrechte wende dich an Roger Züst (Rozu Apps):

**Kontakt per E-Mail:** [roger_zuest@hotmail.com](mailto:roger_zuest@hotmail.com)

Bitte veröffentliche keine privaten Adressen, Standortdaten oder anderen Personendaten in öffentlichen GitHub-Issues.
