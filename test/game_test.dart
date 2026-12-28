import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plzbingo/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SameDraw implements Random {
  int calls = 0;
  @override
  int nextInt(int max) {
    expect(max, 3190);
    calls++;
    return 0;
  }

  @override
  bool nextBool() => throw UnimplementedError();
  @override
  double nextDouble() => throw UnimplementedError();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final catalog = PlzCatalog.fromBundledCsv(
    File('assets/plzDE.csv').readAsStringSync(),
  );
  final rows = PlzEntry.groupRows(catalog.rows);
  test('The four-digit PLZ is the unit of play', () {
    expect(rows.length, 3190);
    expect(rows.values.fold<int>(0, (n, v) => n + v.orte.length), 4073);
    expect(rows['1945']!.summary, 'Liddes +11');
    expect(rows['5600']!.summary, 'Lenzburg, Ammerswil AG');
    expect(rows['9490']!.kanton, 'FL');
    expect(catalog.label, 'Datenstand: 01.12.2026');
    final json = catalog.toJson();
    expect(PlzCatalog.fromJson(json).rowsSha256, catalog.rowsSha256);
    json['rowsSha256'] = 'invalid';
    expect(() => PlzCatalog.fromJson(json), throwsFormatException);
  });

  testWidgets(
    'One tap = one independent draw. Repeats, newest first, no persisted history.',
    (tester) async {
      SharedPreferences.setMockInitialValues({'start': 'Bern'});
      final random = _SameDraw();
      final screen = MaterialApp(
        home: PlzScreen(loadCatalog: () async => catalog, random: random),
      );
      await tester.binding.setSurfaceSize(const Size(320, 600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(screen);
      await tester.pumpAndSettle();
      expect(find.text('Startort: Bern'), findsOneWidget);
      expect(find.text('PLZ: 3190'), findsOneWidget);
      expect(find.text('Orte: 4073'), findsOneWidget);
      expect(find.text('Gemeinde'), findsNothing);
      final info = find.byTooltip('Informationen und Datenquellen');
      final refresh = find.byTooltip('PLZ-Daten aktualisieren');
      expect(tester.getCenter(info).dx, tester.getCenter(refresh).dx);
      expect(tester.getCenter(find.text('Datenstand: 01.12.2026')).dx, 160);
      for (var i = 0; i < 3; i++) {
        await tester.tap(find.text('Nächste PLZ'));
        await tester.pumpAndSettle();
      }
      expect(random.calls, 3);
      expect(find.text('1000'), findsNWidgets(3));
      expect(find.text('Ziehungen: 3'), findsOneWidget);
      expect(
        tester.getTopLeft(find.byKey(const ValueKey(3))).dy,
        lessThan(tester.getTopLeft(find.byKey(const ValueKey(2))).dy),
      );
      expect((await SharedPreferences.getInstance()).getKeys(), {'start'});
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(screen);
      await tester.pumpAndSettle();
      expect(find.text('Ziehungen: 0'), findsOneWidget);
      expect(find.text('1000'), findsNothing);
      await tester.tap(info);
      await tester.pumpAndSettle();
      expect(find.text('Informationen'), findsOneWidget);
      expect(find.text('PLZBingo · Version 1.0.0 · Rozu Apps'), findsOneWidget);
      expect(find.text('transport.opendata.ch'), findsOneWidget);
      expect(find.text('swisstopo'), findsOneWidget);
      await tester.tap(find.text('Schliessen'));
      await tester.pumpAndSettle();
      await tester.binding.setSurfaceSize(const Size(640, 280));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nächste PLZ'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  test('A new version and invalid data cannot reuse an old boundary', () async {
    final dir = await Directory.systemTemp.createTemp();
    addTearDown(() => dir.delete(recursive: true));
    final store = BoundaryStore(() async => dir);
    await store.write('5400', 'one', {
      'results': [
        {
          'properties': {'plz': '5400'},
          'geometry': {
            'type': 'Polygon',
            'coordinates': [
              [
                [8, 47],
                [9, 47],
                [9, 48],
                [8, 48],
                [8, 47],
              ],
              [
                [8.25, 47.25],
                [8.25, 47.75],
                [8.75, 47.75],
                [8.75, 47.25],
                [8.25, 47.25],
              ],
            ],
          },
        },
      ],
    });
    final a = (await store.read('5400', 'one'))!;
    expect(a.contains(const GeoPoint(47.5, 8.5)), false);
    expect(a.contains(a.insidePoints.first), true);
    expect(await store.read('5400', 'two'), isNull);
    final file = await dir.list(recursive: true).where((f) => f is File).single;
    await File(file.path).writeAsString('broken');
    expect(await store.read('5400', 'one'), isNull);
  });

  test(
    'Request queue stays bounded after errors and cache shares attempts',
    () async {
      final queue = RequestQueue(2);
      var parallel = 0, peak = 0;
      await Future.wait(
        List.generate(
          12,
          (i) => queue
              .run(() async {
                parallel++;
                peak = max(peak, parallel);
                await Future<void>.delayed(const Duration(milliseconds: 2));
                parallel--;
                if (i == 2) throw StateError('failed');
                return i;
              })
              .catchError((_) => -1),
        ),
      );
      expect(peak, 2);
      final cache = FutureCache<int>();
      final fail = cache.get('x', () async => throw StateError('failed'));
      expect(cache.get('x', () async => 2), same(fail));
      await expectLater(fail, throwsStateError);
      expect(await cache.get('x', () async => 3), 3);
    },
  );
}
