# Hinweise zu Drittsoftware und Daten

PLZBingo verwendet Flutter/Dart und fremde Softwarepakete. Rechte und Pflichten aus deren Lizenzen gelten unabhängig von der Lizenz des PLZBingo-eigenen Codes. Die Datensätze fallen ebenfalls nicht automatisch unter die Lizenz des App-Codes.

## Softwarepakete

Die Datei [pubspec.lock](pubspec.lock) hält die exakten Versionen der direkten und transitiven Dart-/Flutter-Abhängigkeiten fest. Die Lizenztexte werden von Flutter aus den `LICENSE`-Dateien der Pakete gesammelt; sie stehen in der erzeugten APK in den Flutter-Assets als `NOTICES` bzw. `NOTICES.Z` und können innerhalb der App unter **Informationen → Open-Source-Lizenzen** angezeigt werden.

- [Flutter SDK](https://github.com/flutter/flutter/blob/master/LICENSE), einschliesslich Flutter-Lokalisierung.
- [Dart SDK](https://github.com/dart-lang/sdk/blob/main/LICENSE).
- [Gradle Wrapper 9.5.0](https://github.com/gradle/gradle/blob/v9.5.0/LICENSE) (Apache-2.0; Lizenztext im Wrapper-JAR und Hinweise in den Startskripten).

Direkte Softwareabhängigkeiten aus pub.dev (zu den Lizenzinformationen der im Lockfile festgehaltenen Versionen):

- [archive 4.8.3](https://pub.dev/packages/archive/versions/4.8.3/license)
- [crypto 3.0.8](https://pub.dev/packages/crypto/versions/3.0.8/license)
- [csv 6.0.0](https://pub.dev/packages/csv/versions/6.0.0/license)
- [cupertino_ui 1.1.8](https://pub.dev/packages/cupertino_ui/versions/1.1.8/license)
- [flutter_map 8.4.0](https://pub.dev/packages/flutter_map/versions/8.4.0/license)
- [geolocator 14.2.0](https://pub.dev/packages/geolocator/versions/14.2.0/license)
- [http 1.6.0](https://pub.dev/packages/http/versions/1.6.0/license)
- [latlong2 0.9.1](https://pub.dev/packages/latlong2/versions/0.9.1/license)
- [material_ui 1.14.0](https://pub.dev/packages/material_ui/versions/1.14.0/license)
- [path_provider 2.1.6](https://pub.dev/packages/path_provider/versions/2.1.6/license)
- [shared_preferences 2.5.6](https://pub.dev/packages/shared_preferences/versions/2.5.6/license)
- [url_launcher 6.3.2](https://pub.dev/packages/url_launcher/versions/6.3.2/license)

Der Lizenzbildschirm zeigt die von Flutter erfassten Lizenztexte. Für zusätzliche native Android-Abhängigkeiten oder Bestandteile der Toolchain können eigene Lizenz- bzw. Hinweispflichten gelten. Beim Aktualisieren oder Verteilen der Drittsoftware dürfen deren mitgelieferte Copyright- und Lizenzhinweise nicht entfernt werden. Prüfe bei Änderungen der Abhängigkeiten erneut die vollständigen Lizenztexte und etwaige besondere Hinweispflichten.

## Externe Datenquellen

Die Zuordnung von Datenquellen, Lizenzbedingungen und erforderlichen Quellenangaben ist separat in [DATA_SOURCES.md](DATA_SOURCES.md) beschrieben. Dort sind insbesondere die amtlichen Geodaten (swisstopo), die Haltestellen (BAV), der Fahrplandienst und OpenStreetMap aufgeführt.

Informationen zur Datenbearbeitung findest du unter [PRIVACY.md](PRIVACY.md).
