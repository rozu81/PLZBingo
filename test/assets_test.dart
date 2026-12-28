import 'package:flutter_test/flutter_test.dart';
import 'package:plzbingo/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final geography = BundledGeography();

  test('Nearby postcodes sharing one town have different stops', () async {
    final areas = await Future.wait([
      geography.area('5400'),
      geography.area('5404'),
    ]);
    final stops = await Future.wait(areas.map(geography.stationsFor));
    final baden = stops.first.singleWhere((s) => s.id == '8503504');
    expect(baden.name, 'Baden');
    expect(baden.rail, isTrue);
    expect(areas.last.contains(baden.point), isFalse);
    expect(stops.last.any((s) => s.id == baden.id), isFalse);
    expect(stops.last.any((s) => s.id == '8578681'), isTrue);
    for (var i = 0; i < areas.length; i++) {
      expect(stops[i].every((s) => areas[i].contains(s.point)), isTrue);
    }
  });

  test('The bundled boundaries and stops include Liechtenstein', () async {
    final area = await geography.area('9490');
    final stops = await geography.stationsFor(area);
    expect(stops.any((s) => s.name == 'Vaduz, Post'), isTrue);
    expect(area.contains(const GeoPoint(47.138384, 9.521739)), isTrue);
  });

  test('A missing postcode does not break subsequent indexed reads', () async {
    await expectLater(geography.area('0000'), throwsA(isA<LookupFailure>()));
    expect((await geography.area('1000')).plz, '1000');
  });
}
