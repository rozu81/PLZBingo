import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:plzbingo/main.dart';

const _inside = GeoPoint(47.48, 8.31);
const _outside = GeoPoint(47.41, 8.25);
final _day = DateTime.utc(2026, 12, 28, 9);
final _baden = PlzEntry.groupRows([
  const PlzRow('5404', 'Baden', 'Baden', 'AG'),
])['5404']!;

PostcodeArea _area(String plz) => PostcodeArea.fromResponse(plz, {
  'results': [
    {
      'properties': {'plz': plz},
      'geometry': {
        'type': 'Polygon',
        'coordinates': [
          [
            [8.30, 47.47],
            [8.32, 47.47],
            [8.32, 47.49],
            [8.30, 47.49],
            [8.30, 47.47],
          ],
        ],
      },
    },
  ],
});

Map<String, Object?> _station(String name, String id, GeoPoint? p) => {
  'name': name,
  'id': id,
  if (p != null) 'coordinate': {'x': p.lat, 'y': p.lon},
};

Map<String, dynamic> _route({
  String name = 'Baden, Test',
  String id = '8501100',
  GeoPoint? point = _inside,
  int departure = 5,
  int arrival = 40,
  int transfers = 0,
}) => {
  'from': {
    'station': {'name': 'Bern'},
    'departureTimestamp': _day.millisecondsSinceEpoch ~/ 1000 + departure * 60,
  },
  'to': {
    'station': _station(name, id, point),
    'arrivalTimestamp': _day.millisecondsSinceEpoch ~/ 1000 + arrival * 60,
  },
  'transfers': transfers,
};

TravelService _make(
  FutureOr<List<Object?>> Function(Uri uri) handle, {
  Future<PostcodeArea> Function(String)? areaFor,
  Future<GeoPoint> Function(String, bool)? locate,
  Future<List<StationCandidate>> Function(PostcodeArea)? stations,
  Duration timeLimit = const Duration(seconds: 3),
}) => TravelService(
  client: MockClient((r) async {
    final key = r.url.path.endsWith('locations') ? 'stations' : 'connections';
    return http.Response.bytes(
      utf8.encode(jsonEncode({key: await handle(r.url)})),
      200,
    );
  }),
  areaFor: areaFor ?? (plz) async => _area(plz),
  locate: locate ?? (p, li) async => _inside,
  request: <T>(Future<T> Function() task) => task(),
  stationsFor: stations,
  now: () => _day,
  timeLimit: timeLimit,
);

void main() {
  test('A name query can be verified by a local stop ID alone', () async {
    final service = _make(
      (uri) => [_route(id: '1', point: null)],
      stations: (area) async => [
        const StationCandidate('1', 'Baden, Test', _inside),
      ],
    );
    final r = await service.travel('Bern', _baden);
    expect(r.verified, isTrue);
    expect(r.stop, _inside);
  });

  test('The first city result can be in a different postcode', () async {
    final seen = <String>[];
    final service = _make(
      (uri) {
        final target = uri.queryParameters['to']!;
        seen.add(target);
        if (target == 'Baden') {
          return [_route(name: 'Baden', id: '1', point: _outside)];
        }
        return [_route(name: 'Baden, Zentrum', id: '2')];
      },
      stations: (_) async => [
        const StationCandidate('1', 'Baden', _outside, rail: true),
        const StationCandidate('2', 'Baden, Zentrum', _inside),
      ],
    );
    final r = await service.travel('Bern', _baden);
    expect(r.destination, 'Baden, Zentrum');
    expect(r.verified, isTrue);
    expect(r.stop!.lat, _inside.lat);
    expect(seen, ['Baden', '2']);
  });

  test('Compare arrival times across destinations and use timestamps when duration is absent', () async {
    final service = _make(
      (uri) {
        final target = uri.queryParameters['to'];
        if (target == 'Baden') {
          return [
            _route(arrival: 35, departure: 25),
            _route(arrival: 31, departure: 2),
          ];
        }
        return [
          _route(
            name: 'Baden, Schnell',
            id: '22',
            arrival: 30,
            departure: 3,
            point: const GeoPoint(47.485, 8.315),
            transfers: 2,
          ),
        ];
      },
      stations: (_) async => [
        const StationCandidate('22', 'Baden, Schnell', GeoPoint(47.485, 8.315)),
      ],
    );
    final r = await service.travel('Bern', _baden);
    expect(r.destination, 'Baden, Schnell');
    expect(r.minutes, 27);
    expect(r.label, '27 min');
    expect(r.transfers, 2);
    expect(r.departure.hour, 10);
    expect(r.arrival.minute, 30);
  });

  test(
    'A walking endpoint inside cannot validate an alighting stop outside',
    () async {
      final service = _make((uri) {
        if (uri.path.endsWith('locations')) return [];
        return [
          _route()
            ..['sections'] = [
              {
                'journey': {'name': 'S1'},
                'arrival': _route(point: _outside)['to'],
              },
              {
                'journey': null,
                'walk': {'duration': 600},
                'arrival': _route()['to'],
              },
            ],
        ];
      });
      await expectLater(
        service.travel('Bern', _baden),
        throwsA(isA<LookupFailure>()),
      );
    },
  );

  test('Use the alighting stop and its time instead of the final walking destination', () async {
    final service = _make(
      (uri) => [
        _route(name: 'Haus', point: _outside, arrival: 75)
          ..['sections'] = [
            {
              'journey': {'name': 'Bus'},
              'arrival': _route(name: 'Dorf', arrival: 60)['to'],
            },
            {
              'walk': {'duration': 900},
              'arrival': _route(point: _outside)['to'],
            },
          ],
      ],
    );
    final r = await service.travel('Bern', _baden);
    expect(r.verified, isTrue);
    expect(r.destination, 'Dorf');
    expect(r.minutes, 55);
  });

  test(
    'A missing boundary can only yield an unverified timetable result',
    () async {
      final service = _make(
        (uri) => [_route()],
        areaFor: (_) async => throw const LookupFailure('offline'),
      );
      final r = await service.travel('Bern', _baden);
      expect(r.verified, isFalse);
    },
  );

  test('Known station IDs can resolve a missing coordinate, but outside stops remain excluded', () async {
    final service = _make((uri) {
      if (uri.path.endsWith('locations')) {
        return [
          _station('Falsche Haltestelle', '2', _outside),
          _station('Baden, Dorf', '3', _inside),
        ];
      }
      if (uri.queryParameters['to'] == '3') {
        return [_route(id: '3', point: null)];
      }
      return [];
    });
    final r = await service.travel('Bern', _baden);
    expect(r.verified, isTrue);
    expect(r.stop!.lon, _inside.lon);
  });

  test(
    'Use delayed arrival, ignore cancelled departures and past connections',
    () async {
      final service = _make(
        (uri) => [
          _route(arrival: 15)..['cancelled'] = true,
          _route(departure: -14, arrival: 12),
          _route(arrival: 20)
            ..['to']['prognosis'] = {'arrival': '2026-12-28T10:46:00+0100'},
          _route(name: 'Baden, Dorf', arrival: 30),
        ],
      );
      final r = await service.travel('Bern', _baden);
      expect(r.destination, 'Baden, Dorf');
      expect(r.arrival.minute, 30);
    },
  );

  test('Missing announced arrival can be recovered from duration', () async {
    final row = _route();
    row['to'].remove('arrivalTimestamp');
    row['duration'] = '00d01:15:00';
    final r = await _make((_) => [row]).travel('Bern', _baden);
    expect(r.minutes, 75);
  });

  test(
    'Liechtenstein uses its own country code for the postcode fallback',
    () async {
      var usedLI = false;
      final entry = PlzEntry.groupRows([
        const PlzRow('9490', 'Vaduz', 'Vaduz', 'FL'),
      ])['9490']!;
      final service = _make(
        (u) => u.queryParameters['to'] == '47.48,8.31' ? [_route()] : [],
        locate: (p, li) async {
          usedLI = li;
          return _inside;
        },
      );
      final r = await service.travel('Bern', entry);
      expect(usedLI, isTrue);
      expect(r.verified, isTrue);
    },
  );

  test(
    'One total budget, even when the polygon and the timetable stall',
    () async {
      final service = _make(
        (u) => Completer<List<Object?>>().future,
        areaFor: (_) => Completer<PostcodeArea>().future,
        timeLimit: const Duration(milliseconds: 45),
      );
      final watch = Stopwatch()..start();
      await expectLater(
        service.travel('Bern', _baden),
        throwsA(isA<LookupFailure>()),
      );
      expect(watch.elapsed, lessThan(const Duration(seconds: 1)));
    },
  );

  test('No explosion of requests for postcodes with many villages', () async {
    final entry = PlzEntry.groupRows([
      for (var n = 0; n < 25; n++)
        PlzRow('1945', 'Ort $n', 'Gemeinde $n', 'VS'),
    ])['1945']!;
    var calls = 0;
    final service = _make((u) {
      calls++;
      return [];
    });
    await expectLater(
      service.travel('Bern', entry),
      throwsA(isA<LookupFailure>()),
    );
    expect(calls, lessThanOrEqualTo(7));
  });

  test(
    'Swiss daylight saving changes affect clock times but not elapsed time',
    () {
      final r = TravelInfo(
        origin: 'A',
        destination: 'B',
        departureUtc: DateTime.utc(2026, 3, 29, 0, 30),
        arrivalUtc: DateTime.utc(2026, 3, 29, 1, 30),
        transfers: 0,
        stop: _inside,
        verified: true,
      );
      expect(r.departure.hour, 1);
      expect(r.arrival.hour, 3);
      expect(r.minutes, 60);
      expect(TravelInfo.swissTime(DateTime.utc(2026, 10, 25, 1, 30)).hour, 2);
    },
  );
}
