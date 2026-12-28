import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:plzbingo/main.dart';

void main() {
  test('Official postcode lookup uses exact matches only', () async {
    final client = MockClient((request) async {
      expect(request.url.host, 'api3.geo.admin.ch');
      expect(request.url.path, '/rest/services/ech/SearchServer');
      expect(request.url.queryParameters['searchText'], '9490');
      expect(request.url.queryParameters['origins'], 'zipcode');
      return http.Response(
        jsonEncode({
          'results': [
            {
              'attrs': {'detail': '9491', 'lat': 47.2, 'lon': 9.6},
            },
            {
              'attrs': {'detail': '9490', 'lat': 47.14, 'lon': 9.52},
            },
          ],
        }),
        200,
      );
    });
    addTearDown(client.close);
    final point = await PlaceSearch.locate('9490', client);
    expect(point.lat, 47.14);
    expect(point.lon, 9.52);
  });

  test('No fuzzy or invalid location is accepted', () async {
    final client = MockClient(
      (_) async => http.Response(
        jsonEncode({
          'results': [
            {
              'attrs': {'detail': '5601', 'lat': 47, 'lon': 8},
            },
            {
              'attrs': {'detail': '5600', 'lat': 99, 'lon': 8},
            },
          ],
        }),
        200,
      ),
    );
    addTearDown(client.close);
    await expectLater(
      PlaceSearch.locate('5600', client),
      throwsA(isA<LookupFailure>()),
    );
  });
}
