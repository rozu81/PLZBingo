part of '../main.dart';

/// Bundled data never depends on the history of the game. Simultaneous
/// searches share the same pending asset reads and indexes.
class BundledGeography {
  late final Future<_AreaIndex> _areas = _loadAreas();
  late final Future<List<StationCandidate>> _stops = _loadStops();

  Future<PostcodeArea> area(String plz) async {
    final index = await _areas;
    final range = index.ranges[plz];
    if (range is! List || range.length != 2) {
      throw LookupFailure(
        'Die PLZ $plz ist nicht im mitgelieferten Kartensatz.',
      );
    }
    final offset = range[0] as int;
    final length = range[1] as int;
    if (offset < 0 || length <= 0 || offset + length > index.body.length) {
      throw LookupFailure('Die Kartendaten für PLZ $plz sind unvollständig.');
    }
    // Copy just this gzip member. Sending a view could transfer the entire
    // backing buffer to a worker on each lookup.
    final chunk = index.body.sublist(offset, offset + length);
    return compute(_decodeArea, (plz, chunk));
  }

  Future<List<StationCandidate>> stationsFor(PostcodeArea area) async {
    final stops = await _stops;
    // The sorted latitude index works for any version of the boundary.
    var low = 0;
    var high = stops.length;
    while (low < high) {
      final mid = (low + high) ~/ 2;
      if (stops[mid].point.lat < area.south) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    final result = <StationCandidate>[];
    for (var i = low; i < stops.length; i++) {
      final p = stops[i].point;
      if (p.lat > area.north) break;
      if (p.lon >= area.west && p.lon <= area.east && area.contains(p)) {
        result.add(stops[i]);
      }
    }
    return result;
  }

  static Future<_AreaIndex> _loadAreas() async {
    // A uint32 header size, a JSON table of offsets relative to the body,
    // then one independently compressed GeoJSON MultiPolygon per postcode.
    final data = await rootBundle.load('assets/areas.bin');
    if (data.lengthInBytes < 4) {
      throw const LookupFailure('Die mitgelieferten Kartendaten fehlen.');
    }
    final bodyStart = 4 + data.getUint32(0, Endian.little);
    if (bodyStart >= data.lengthInBytes) {
      throw const LookupFailure(
        'Die mitgelieferten Kartendaten sind unvollständig.',
      );
    }
    final bytes = Uint8List.sublistView(data);
    final ranges = await compute(_decodeIndex, bytes.sublist(4, bodyStart));
    return (body: Uint8List.sublistView(bytes, bodyStart), ranges: ranges);
  }

  static Map<String, dynamic> _decodeIndex(Uint8List bytes) =>
      jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;

  static PostcodeArea _decodeArea((String, Uint8List) input) {
    final (plz, data) = input;
    final polygons = jsonDecode(utf8.decode(gzip.decode(data)));
    return PostcodeArea.fromResponse(plz, {
      'results': [
        {
          'properties': {'plz': plz},
          'geometry': {'type': 'MultiPolygon', 'coordinates': polygons},
        },
      ],
    });
  }

  static Future<List<StationCandidate>> _loadStops() async {
    final data = await rootBundle.load('assets/stations.json.gz');
    return compute(_decodeStops, Uint8List.sublistView(data));
  }

  static List<StationCandidate> _decodeStops(Uint8List data) {
    final rows = jsonDecode(utf8.decode(gzip.decode(data))) as List;
    return [
      for (final r in rows)
        StationCandidate(
          r[0] as String,
          r[1] as String,
          GeoPoint((r[2] as num).toDouble(), (r[3] as num).toDouble()),
          rail: r[4] as bool,
        ),
    ]..sort((a, b) => a.point.lat.compareTo(b.point.lat));
  }
}

typedef _AreaIndex = ({Uint8List body, Map<String, dynamic> ranges});
