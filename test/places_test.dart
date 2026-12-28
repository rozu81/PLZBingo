import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:plzbingo/main.dart';

Future<T> _run<T>(Future<T> Function() action) => action();

final _area = PostcodeArea.fromResponse('5400', {
  'results': [
    {
      'properties': {'plz': '5400'},
      'geometry': {
        'type': 'Polygon',
        'coordinates': [
          [
            [8, 47],
            [8.4, 47],
            [8.4, 47.5],
            [8, 47.5],
            [8, 47],
          ],
          [
            [8.2, 47.2],
            [8.3, 47.2],
            [8.3, 47.3],
            [8.2, 47.3],
            [8.2, 47.2],
          ],
        ],
      },
    },
  ],
});

Map<String, dynamic> _poi(
  int id, {
  String type = 'node',
  double lat = 47.1,
  double lon = 8.1,
  String? name,
  Map<String, String> tags = const {},
}) => {
  'id': id,
  'type': type,
  if (type == 'node') ...{
    'lat': lat,
    'lon': lon,
  } else
    'center': {'lat': lat, 'lon': lon},
  'tags': {'amenity': 'restaurant', 'name': ?name, ...tags},
};

http.Response _reply(List<Object> places, {String? remark}) =>
    http.Response.bytes(
      utf8.encode(jsonEncode({'elements': places, 'remark': ?remark})),
      200,
    );

Future<PlaceInfo> _search(List<Object> elements) => PlacesService(
  client: MockClient((_) async => _reply(elements)),
  request: _run,
).places(_area);

void main() {
  test('Preserves distinct branches and unnamed sites, including shared numeric IDs', () async {
    final info = await _search([
      _poi(1, name: 'Café Uno'),
      _poi(1, name: 'Café Uno'),
      _poi(1, type: 'way', name: 'Café Uno', lat: 47.11),
      _poi(2),
      _poi(3, lat: 47.12),
      _poi(4, name: 'Café Uno', lat: 47.10001),
    ]);
    expect(
      info.restaurants.map((p) => p.id),
      unorderedEquals(['node/1', 'way/1', 'node/2', 'node/3', 'node/4']),
    );
    expect(
      info.restaurants.where((p) => p.name == '(ohne Namen)'),
      hasLength(2),
    );
  });

  test(
    'Combines a point and a building at the same site without losing details',
    () async {
      final info = await _search([
        _poi(
          1,
          type: 'way',
          name: 'Gasthof  Bären',
          lat: 47.10003,
          tags: {
            'tourism': 'hotel',
            'addr:street': 'Marktgasse',
            'addr:housenumber': '10',
            'addr:city': 'Baden',
            'opening_hours': 'Mo-Fr 11:00-14:00',
          },
        ),
        _poi(
          2,
          name: 'Gasthof Bären',
          tags: {
            'contact:phone': '+41 56 000 00 00',
            'website': 'hotel.example.org',
          },
        ),
        _poi(
          3,
          type: 'way',
          name: 'Gasthof Bären',
          lat: 47.10001,
          tags: {
            'addr:street': 'Marktgasse',
            'addr:housenumber': '12',
            'addr:city': 'Baden',
          },
        ),
      ]);
      expect(info.restaurants, hasLength(2));
      final hotel = info.hotels.single;
      expect(hotel.kinds, containsAll([PlaceKind.hotel, PlaceKind.restaurant]));
      expect(hotel.id, 'node/2');
      expect(hotel.address, 'Marktgasse 10, 5400 Baden');
      expect(hotel.phone, '+41 56 000 00 00');
      expect(hotel.website, Uri.parse('https://hotel.example.org'));
      expect(hotel.openingHours, 'Mo-Fr 11:00-14:00');
    },
  );

  test(
    'Applies holes and declared postcodes and filters unsafe website links',
    () async {
      final info = await _search([
        _poi(1, lat: 47.25, lon: 8.25),
        _poi(2, lat: 48),
        _poi(3, tags: {'addr:postcode': '5404'}),
        _poi(
          4,
          type: 'way',
          name: 'Pub',
          tags: {'amenity': 'pub', 'website': 'javascript:alert(42)'},
        ),
        _poi(
          5,
          name: 'Gasthaus',
          tags: {'website': 'https://x:y@example.org/'},
        ),
        _poi(6, name: 'Bowling', tags: {'amenity': 'bowling'}),
        {
          'id': 12,
          'tags': {'amenity': 'restaurant'},
        },
      ]);
      expect(info.restaurants.single.id, 'node/5');
      expect(info.restaurants.single.website, isNull);
      expect(info.bars.single.id, 'way/4');
      expect(info.bars.single.website, isNull);
    },
  );

  test('Uses one identifiable POST request and respects throttling', () async {
    var calls = 0;
    final service = PlacesService(
      client: MockClient((request) async {
        calls++;
        expect(request.url.host, 'overpass.private.coffee');
        expect(request.url.path, '/api/interpreter');
        expect(request.url.hasQuery, isFalse);
        expect(request.method, 'POST');
        expect(request.headers['user-agent'], contains('PLZBingo/1.0.0'));
        final query = Uri.splitQueryString(request.body)['data'];
        expect(query, contains('restaurant'));
        expect(query, contains('hotel'));
        return http.Response('Too many requests', 429);
      }),
      request: _run,
    );
    await expectLater(service.places(_area), throwsA(isA<LookupFailure>()));
    expect(calls, 1);
  });

  test(
    'Partial results are labelled and unavailability is not a zero count',
    () async {
      final service = PlacesService(
        client: MockClient((_) async => _reply([_poi(3)], remark: 'timeout')),
        request: _run,
      );
      final info = await service.places(_area);
      expect(info.warning, isNotNull);
      expect(info.restaurants.single.id, 'node/3');
      final offline = PlacesService(
        client: MockClient((_) async => http.Response('Busy', 503)),
        request: _run,
      );
      await expectLater(offline.places(_area), throwsA(isA<LookupFailure>()));
    },
  );

  testWidgets(
    'Contact sheet fits a narrow screen and returns to the selected map pin',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var tapped = false;
      final place = Place(
        id: 'node/1',
        name: 'Gasthof & Restaurant zum Weissen Kreuz',
        point: const GeoPoint(47.1, 8.1),
        kinds: const {PlaceKind.restaurant},
        address: 'Lange Marktgasse 10, 5400 Baden',
        phone: '+41 56 000 00 00',
        openingHours: 'Mo-Fr 11:00-14:00; Su off',
        website: Uri.parse('https://restaurant.example.org'),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showPlaceDetails(
                  context,
                  place,
                  onMap: () => tapped = true,
                ),
                child: const Text('Details'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Details'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Öffnungszeiten'), findsOneWidget);
      expect(find.text('Mo-Fr 11:00-14:00\nSo geschlossen'), findsOneWidget);
      await tester.tap(find.text('Auf Karte anzeigen'));
      await tester.pumpAndSettle();
      expect(tapped, isTrue);
      expect(find.byType(AlertDialog), findsNothing);
    },
  );
}
