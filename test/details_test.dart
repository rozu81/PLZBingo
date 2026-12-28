import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plzbingo/main.dart';

class SampleServices extends LookupServices {
  int lookups = 0;
  bool fail = false;
  static const stop = GeoPoint(47.47, 8.31);

  @override
  Future<PostcodeArea> area(String plz) async =>
      PostcodeArea.fromResponse(plz, {
        'results': [
          {
            'properties': {'plz': plz},
            'geometry': {
              'type': 'Polygon',
              'coordinates': [
                [
                  [8.30, 47.46],
                  [8.32, 47.46],
                  [8.32, 47.49],
                  [8.30, 47.49],
                  [8.30, 47.46],
                ],
              ],
            },
          },
        ],
      });

  @override
  Future<TravelInfo> travel(
    String start,
    PlzEntry entry, {
    bool refresh = false,
  }) async {
    lookups++;
    if (fail) throw const LookupFailure('Fahrplan nicht verfügbar');
    return TravelInfo(
      origin: start,
      destination: 'Baden, Kantonsspital',
      departureUtc: DateTime.utc(2026, 12, 28, 8, 14),
      arrivalUtc: DateTime.utc(2026, 12, 28, 9, 32),
      transfers: 1,
      stop: stop,
      verified: true,
    );
  }

  @override
  Future<PlaceInfo> places(String plz, {bool refresh = false}) async =>
      PlaceInfo(
        const [],
        const [
          Place(
            id: '1',
            name: 'Bistro am Park',
            point: GeoPoint(47.48, 8.31),
            kinds: {PlaceKind.restaurant},
          ),
          Place(
            id: '2',
            name: 'Restaurant Linde',
            point: GeoPoint(47.471, 8.31),
            kinds: {PlaceKind.restaurant},
            address: 'Dorfstrasse 8',
          ),
        ],
        const [],
        plz: plz,
      );
}

void main() {
  final rows = PlzEntry.groupRows(
    PlzCatalog.fromBundledCsv(File('assets/plzDE.csv').readAsStringSync()).rows,
  );
  Future<SampleServices> show(
    WidgetTester tester,
    String plz, {
    bool fail = false,
  }) async {
    final services = SampleServices()..fail = fail;
    addTearDown(services.close);
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          brightness: Brightness.dark,
          colorSchemeSeed: Colors.red,
        ),
        home: Scaffold(
          body: PlaceSheet(
            entry: rows[plz]!,
            start: 'Bern',
            services: services,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return services;
  }

  testWidgets(
    'Timetable stays readable, places sort by distance, site details open',
    (tester) async {
      final services = await show(tester, '5404');
      expect(find.text('09:14'), findsOneWidget);
      expect(find.text('10:32'), findsOneWidget);
      expect(find.text('1 h 18 min  ·  1 Umstieg'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('09:14')).dy,
        lessThan(tester.getTopLeft(find.text('10:32')).dy),
      );
      await tester.tap(find.byTooltip('Verbindung aktualisieren'));
      await tester.pumpAndSettle();
      expect(services.lookups, 2);
      await tester.ensureVisible(find.text('Restaurants (2)'));
      await tester.tap(find.text('Restaurants (2)'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Bistro am Park'));
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.text('Restaurant Linde')).dy,
        lessThan(tester.getTopLeft(find.text('Bistro am Park')).dy),
      );
      expect(find.text('111 m'), findsOneWidget);
      expect(find.text('1.1 km'), findsOneWidget);
      await tester.tap(find.text('Restaurant Linde'));
      await tester.pumpAndSettle();
      expect(find.text('Adresse'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('All localities remain accessible during timetable failure', (
    tester,
  ) async {
    final services = await show(tester, '1945', fail: true);
    expect(find.text('Fahrplan nicht verfügbar'), findsOneWidget);
    expect(find.text('Karte'), findsOneWidget);
    expect(find.text('Restaurants (2)'), findsOneWidget);
    services.fail = false;
    await tester.tap(find.text('Erneut versuchen'));
    await tester.pumpAndSettle();
    expect(find.text('Fahrplan nicht verfügbar'), findsNothing);
    await tester.tap(find.text('Liddes +11'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Petit Vichères (Liddes)'), findsOneWidget);
    expect(find.text('Gemeinde · Liddes'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
