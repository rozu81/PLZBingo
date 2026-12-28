import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:plzbingo/main.dart';

void main() {
  final base = PlzCatalog.fromBundledCsv(
    File('assets/plzDE.csv').readAsStringSync(),
  );
  const download = 'https://data.geo.admin.ch/example_4326.csv.zip';
  http.Response version(String checksum, DateTime date) => http.Response(
    jsonEncode({
      'properties': {'datetime': date.toUtc().toIso8601String()},
      'assets': {
        'example_4326.csv.zip': {
          'href': download,
          'file:checksum': '1220$checksum',
        },
      },
    }),
    200,
  );

  test(
    'Same archive only requests metadata, older release is rejected',
    () async {
      var requests = 0;
      final updater = PlzCatalogUpdater(
        PlzCatalogStore(() => throw StateError('no writes expected')),
      );
      final result = await updater.check(
        base,
        client: MockClient((r) async {
          expect(r.url, PlzCatalogUpdater.metadataUri);
          requests++;
          return version(PlzCatalog.bundledChecksum, PlzCatalog.bundledDate);
        }),
      );
      expect(result.changed, false);
      expect(requests, 1);
      await expectLater(
        updater.check(
          base,
          client: MockClient(
            (r) async =>
                version(PlzCatalog.bundledChecksum, DateTime.utc(2025, 1, 1)),
          ),
        ),
        throwsA(isA<LookupFailure>()),
      );
    },
  );

  test('A corrupt download does not displace a verified list', () async {
    final dir = await Directory.systemTemp.createTemp();
    addTearDown(() => dir.delete(recursive: true));
    final store = PlzCatalogStore(() async => dir);
    await store.write(base);
    final after = PlzCatalog.bundledDate.add(const Duration(days: 31));
    final client = MockClient(
      (r) async => r.url.toString() == download
          ? http.Response('not a zip', 200)
          : version('a' * 64, after),
    );
    await expectLater(
      PlzCatalogUpdater(store).check(base, client: client),
      throwsA(isA<LookupFailure>()),
    );
    expect((await store.read())!.rowsSha256, base.rowsSha256);
    expect((await store.read())!.published, PlzCatalog.bundledDate);
  });
}
