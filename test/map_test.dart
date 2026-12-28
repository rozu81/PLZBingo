import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:plzbingo/main.dart';

class _OfflineTiles extends TileProvider {
  @override
  MemoryImage getImage(TileCoordinates coordinates, TileLayer options) =>
      MemoryImage(TileProvider.transparentImage);
}

class _FakeLocation extends GeolocatorPlatform {
  final fixes = StreamController<Position>.broadcast();
  int checks = 0;
  LocationPermission permission = LocationPermission.deniedForever;

  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<LocationPermission> checkPermission() async {
    checks++;
    return permission;
  }

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) =>
      fixes.stream;
}

// Two adjacent postal subdivisions, with a hole in the western one.
final _area = PostcodeArea.fromResponse('5600', {
  'results': [
    {
      'properties': {'plz': '5600'},
      'geometry': {
        'type': 'MultiPolygon',
        'coordinates': [
          [
            [
              [8.10, 47.10],
              [8.11, 47.10],
              [8.11, 47.11],
              [8.10, 47.11],
              [8.10, 47.10],
            ],
            [
              [8.101, 47.101],
              [8.102, 47.101],
              [8.102, 47.102],
              [8.101, 47.102],
              [8.101, 47.101],
            ],
          ],
          [
            [
              [8.11, 47.10],
              [8.12, 47.10],
              [8.12, 47.11],
              [8.11, 47.11],
              [8.11, 47.10],
            ],
          ],
        ],
      },
    },
  ],
});

const _hotel = Place(
  id: 'node:1',
  name: 'Gasthof zur Linde',
  point: GeoPoint(47.105, 8.105),
  kinds: {PlaceKind.hotel, PlaceKind.restaurant},
);
const _bar = Place(
  id: 'node:2',
  name: 'Bar zur Linde',
  point: GeoPoint(47.105, 8.105),
  kinds: {PlaceKind.bar},
);
const _places = PlaceInfo([_hotel], [_hotel], [_bar], plz: '5600');
final _arrival = TravelInfo(
  origin: 'Zürich HB',
  destination: 'Lenzburg, Bahnhof',
  departureUtc: DateTime.utc(2026, 1, 1, 10),
  arrivalUtc: DateTime.utc(2026, 1, 1, 11),
  transfers: 0,
  stop: const GeoPoint(47.105, 8.115),
  verified: true,
);

Future<void> _showMap(
  WidgetTester tester, {
  Future<PlaceInfo>? places,
  Future<TravelInfo>? travel,
  void Function(BuildContext, Place)? onPlace,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(320, 600);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData.dark(),
      home: PostalMapPage(
        area: _area,
        places: places ?? Future.value(_places),
        travel: travel ?? Future.value(_arrival),
        tileProvider: _OfflineTiles(),
        onPlace: onPlace ?? (_, _) {},
      ),
    ),
  );
  await tester.pump(const Duration(seconds: 6));
}

void main() {
  testWidgets('PLZ-Umriss ohne interne Kante, Aussparung bleibt erhalten', (
    tester,
  ) async {
    await _showMap(tester);
    await tester.pumpAndSettle();
    final polygons = tester.widget<PolygonLayer>(
      find.byWidgetPredicate((w) => w is PolygonLayer),
    );
    expect(polygons.polygons, hasLength(2));
    expect(polygons.polygons.first.holePointsList, hasLength(1));
    final outlines = tester.widget<PolylineLayer>(
      find.byWidgetPredicate((w) => w is PolylineLayer),
    );
    expect(
      outlines.polylines.map((line) => line.points.length - 1),
      unorderedEquals([6, 4]),
    );
    expect(find.text('©swisstopo'), findsOneWidget);
    expect(find.text('POI: © OpenStreetMap'), findsOneWidget);
    expect(find.byTooltip('Eigenen Standort anzeigen'), findsOneWidget);
  });

  testWidgets(
    'ÖV-Ausfall verhindert weder Filter noch Auswahl bei gleicher Adresse',
    (tester) async {
      final travel = Completer<TravelInfo>();
      Place? result;
      await _showMap(
        tester,
        travel: travel.future,
        onPlace: (_, place) => result = place,
      );
      travel.completeError(StateError('Keine Verbindung'));
      await tester.pumpAndSettle();
      expect(find.text('Kein ÖV-Ziel auf der Karte'), findsOneWidget);
      expect(find.byTooltip('2 Betriebe'), findsOneWidget);
      await tester.tap(find.byTooltip('2 Betriebe'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_bar.name));
      await tester.pumpAndSettle();
      expect(result, _bar);
      await tester.tap(find.text('Hotels'));
      await tester.pumpAndSettle();
      // Gasthof still qualifies as a restaurant.
      expect(find.byTooltip('2 Betriebe'), findsOneWidget);
      await tester.tap(find.text('Restaurants'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('2 Betriebe'), findsNothing);
      expect(find.byTooltip(_bar.name), findsOneWidget);
    },
  );

  testWidgets(
    'Haltestelle und Zurücksetzen bleiben bei Ausfall der Betriebssuche nutzbar',
    (tester) async {
      final places = Completer<PlaceInfo>();
      await _showMap(tester, places: places.future);
      places.completeError(StateError('Keine Antwort'));
      await tester.pumpAndSettle();
      expect(find.text('Betriebe nicht verfügbar'), findsOneWidget);
      expect(find.byTooltip(_arrival.destination), findsOneWidget);
      final controller = tester
          .widget<FlutterMap>(find.byType(FlutterMap))
          .mapController!;
      final center = controller.camera.center;
      await tester.tap(find.byTooltip('Ankunftshaltestelle anzeigen'));
      await tester.pumpAndSettle();
      expect(
        controller.camera.center.longitude,
        closeTo(_arrival.stop!.lon, 1e-6),
      );
      await tester.tap(find.byTooltip('Ganzes PLZ-Gebiet anzeigen'));
      await tester.pumpAndSettle();
      expect(controller.camera.center, center);
    },
  );

  testWidgets('Ortung nur auf Wunsch und nur im Vordergrund', (tester) async {
    final previous = GeolocatorPlatform.instance;
    final gps = _FakeLocation();
    GeolocatorPlatform.instance = gps;
    addTearDown(() async {
      GeolocatorPlatform.instance = previous;
      await gps.fixes.close();
    });
    await _showMap(tester);
    await tester.pumpAndSettle();
    expect(gps.checks, 0);
    await tester.tap(find.byTooltip('Eigenen Standort anzeigen'));
    await tester.pumpAndSettle();
    expect(gps.fixes.hasListener, isFalse);
    expect(find.text('Kein Zugriff auf den Standort.'), findsOneWidget);
    gps.permission = LocationPermission.whileInUse;
    await tester.tap(find.byTooltip('Eigenen Standort anzeigen'));
    await tester.pump();
    expect(gps.fixes.hasListener, isTrue);
    gps.fixes.add(
      Position(
        longitude: 8.112,
        latitude: 47.103,
        timestamp: DateTime.utc(2026),
        accuracy: 10,
        altitude: 0,
        altitudeAccuracy: 0,
        heading: 0,
        headingAccuracy: 0,
        speed: 0,
        speedAccuracy: 0,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('innerhalb der PLZ'), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(gps.fixes.hasListener, isFalse);
    expect(find.textContaining('innerhalb der PLZ'), findsNothing);
  });
}
