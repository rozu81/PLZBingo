part of '../main.dart';

/// Coordinates of the centre of a PLZ.
class GeoPoint {
  final double lat;
  final double lon;

  /// Bounding box of the PLZ area.
  final double south;
  final double north;
  final double west;
  final double east;

  const GeoPoint(
    this.lat,
    this.lon, {
    this.south = 0,
    this.north = 0,
    this.west = 0,
    this.east = 0,
  });
}

/// Official four-digit postcode area, including every matching sub-area.
class PostcodeArea {
  final String plz;
  final List<_PostalPolygon> _polygons;
  final double south;
  final double north;
  final double west;
  final double east;

  PostcodeArea._(
    this.plz,
    this._polygons,
    this.south,
    this.north,
    this.west,
    this.east,
  );

  factory PostcodeArea.fromResponse(String plz, Map data) {
    final features = data['results'];
    if (features is! List) {
      throw const LookupFailure('Ungültige Antwort zu den PLZ-Grenzen.');
    }
    // The Find service caps responses at 200 features. Never silently use a
    // potentially truncated postal area.
    if (features.length >= 200) {
      throw const LookupFailure(
        'Die Daten zu den PLZ-Grenzen sind unvollständig.',
      );
    }
    final polygons = <_PostalPolygon>[];
    for (final feature in features) {
      if (feature is! Map) {
        throw const LookupFailure('Ungültiger Eintrag in den PLZ-Grenzdaten.');
      }
      final attributes = feature['properties'] ?? feature['attributes'];
      if (attributes is! Map || '${attributes['plz']}' != plz) {
        continue;
      }
      final geometry = feature['geometry'];
      if (geometry is! Map || geometry['coordinates'] is! List) {
        throw const LookupFailure('Die Geometrie der PLZ-Grenze fehlt.');
      }
      final coordinates = geometry['coordinates'] as List;
      if (geometry['type'] == 'Polygon') {
        polygons.add(_PostalPolygon.fromCoordinates(coordinates));
      } else if (geometry['type'] == 'MultiPolygon') {
        for (final polygon in coordinates) {
          if (polygon is! List) {
            throw const LookupFailure('Ungültige mehrteilige PLZ-Grenze.');
          }
          polygons.add(_PostalPolygon.fromCoordinates(polygon));
        }
      } else {
        throw const LookupFailure(
          'Die Geometrie der PLZ-Grenze wird nicht unterstützt.',
        );
      }
    }
    if (polygons.isEmpty) {
      throw LookupFailure(
        'Für die PLZ $plz wurde kein geografisches Gebiet gefunden.',
        'Gewisse Postleitzahlen sind für Postfächer oder Organisationen reserviert und '
            'haben kein eigenes geografisches Gebiet.',
      );
    }
    var south = polygons.first.south;
    var north = polygons.first.north;
    var west = polygons.first.west;
    var east = polygons.first.east;
    for (final polygon in polygons.skip(1)) {
      south = min(south, polygon.south);
      north = max(north, polygon.north);
      west = min(west, polygon.west);
      east = max(east, polygon.east);
    }
    return PostcodeArea._(
      plz,
      List.unmodifiable(polygons),
      south,
      north,
      west,
      east,
    );
  }

  /// Outer edges are included; holes and gaps between components are excluded.
  bool contains(GeoPoint point) =>
      _polygons.any((polygon) => polygon.contains(point));

  late final List<GeoPoint> insidePoints = [
    for (final part in _polygons) part.interiorPoint(),
  ];

  String get overpassBounds => '($south,$west,$north,$east)';
}

class _PostalPolygon {
  final List<List<GeoPoint>> rings;
  final double south;
  final double north;
  final double west;
  final double east;

  _PostalPolygon._(this.rings, this.south, this.north, this.west, this.east);

  factory _PostalPolygon.fromCoordinates(List coordinates) {
    if (coordinates.isEmpty) {
      throw const LookupFailure('Die PLZ-Grenzdaten enthalten keine Fläche.');
    }
    final rings = <List<GeoPoint>>[];
    for (final rawRing in coordinates) {
      if (rawRing is! List || rawRing.length < 4) {
        throw const LookupFailure(
          'Ungültiger Flächenring in den PLZ-Grenzdaten.',
        );
      }
      final ring = <GeoPoint>[];
      for (final coordinate in rawRing) {
        if (coordinate is! List || coordinate.length < 2) {
          throw const LookupFailure(
            'Ungültige Koordinate in den PLZ-Grenzdaten.',
          );
        }
        // GeoJSON coordinates are [longitude, latitude].
        final lon = double.tryParse('${coordinate[0]}');
        final lat = double.tryParse('${coordinate[1]}');
        if (!PlaceSearch._validPoint(lat, lon)) {
          throw const LookupFailure(
            'Ungültige Koordinate in den PLZ-Grenzdaten.',
          );
        }
        ring.add(GeoPoint(lat!, lon!));
      }
      if (ring.first.lat != ring.last.lat || ring.first.lon != ring.last.lon) {
        throw const LookupFailure(
          'Ein Flächenring der PLZ-Grenze ist nicht geschlossen.',
        );
      }
      rings.add(List.unmodifiable(ring));
    }
    var south = rings.first.first.lat;
    var north = south;
    var west = rings.first.first.lon;
    var east = west;
    for (final point in rings.first) {
      south = min(south, point.lat);
      north = max(north, point.lat);
      west = min(west, point.lon);
      east = max(east, point.lon);
    }
    if (south == north || west == east) {
      throw const LookupFailure(
        'Die PLZ-Grenzdaten enthalten keine gültige Fläche.',
      );
    }
    return _PostalPolygon._(List.unmodifiable(rings), south, north, west, east);
  }

  bool contains(GeoPoint point) {
    if (point.lat < south ||
        point.lat > north ||
        point.lon < west ||
        point.lon > east) {
      return false;
    }
    if (_ringLocation(rings.first, point) == 0) {
      return false;
    }
    for (final hole in rings.skip(1)) {
      if (_ringLocation(hole, point) != 0) {
        return false;
      }
    }
    return true;
  }

  // Scan even-odd spans, including holes. A bounding box centre may be outside.
  GeoPoint interiorPoint() {
    for (final share in [0.5, 0.25, 0.75]) {
      final y = south + (north - south) * share;
      final xs = <double>[];
      for (final ring in rings) {
        for (int i = 1; i < ring.length; i++) {
          final a = ring[i - 1], b = ring[i];
          if ((a.lat > y) != (b.lat > y)) {
            xs.add(a.lon + (b.lon - a.lon) * (y - a.lat) / (b.lat - a.lat));
          }
        }
      }
      xs.sort();
      double widest = 0;
      GeoPoint? best;
      for (int i = 1; i < xs.length; i += 2) {
        final width = xs[i] - xs[i - 1];
        if (width <= widest) continue;
        final point = GeoPoint(y, (xs[i] + xs[i - 1]) / 2);
        if (contains(point)) {
          widest = width;
          best = point;
        }
      }
      if (best != null) return best;
    }
    return rings.first.first;
  }

  // 0 = outside, 1 = inside, 2 = on an edge.
  static int _ringLocation(List<GeoPoint> ring, GeoPoint point) {
    var inside = false;
    const epsilon = 1e-10;
    for (var i = 0, j = ring.length - 1; i < ring.length; j = i++) {
      final a = ring[j];
      final b = ring[i];
      final dx = b.lon - a.lon;
      final dy = b.lat - a.lat;
      final cross = (point.lon - a.lon) * dy - (point.lat - a.lat) * dx;
      if (cross.abs() <= epsilon * max(dx.abs(), dy.abs()) &&
          point.lon >= min(a.lon, b.lon) - epsilon &&
          point.lon <= max(a.lon, b.lon) + epsilon &&
          point.lat >= min(a.lat, b.lat) - epsilon &&
          point.lat <= max(a.lat, b.lat) + epsilon) {
        return 2;
      }
      if ((a.lat > point.lat) != (b.lat > point.lat) &&
          point.lon < a.lon + dx * (point.lat - a.lat) / dy) {
        inside = !inside;
      }
    }
    return inside ? 1 : 0;
  }
}

class PlaceSearch {
  /// Exact official postcode lookup as a last resort for travel searches.
  static Future<GeoPoint> locate(String plz, http.Client client) async {
    plz = plz.trim();
    try {
      final response = await client
          .get(
            Uri.https('api3.geo.admin.ch', '/rest/services/ech/SearchServer', {
              'searchText': plz,
              'type': 'locations',
              'origins': 'zipcode',
              'sr': '4326',
              'limit': '10',
            }),
          )
          .timeout(const Duration(seconds: 5));
      if (response.statusCode != 200) {
        throw LookupFailure('HTTP ${response.statusCode}');
      }
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      final results = data is Map ? data['results'] : null;
      if (results is! List) {
        throw const LookupFailure('Ungültige Antwort der Schweizer PLZ-Suche');
      }
      for (final result in results) {
        if (result is! Map || result['attrs'] is! Map) {
          continue;
        }
        final attrs = result['attrs'] as Map;
        // Avoid accepting a fuzzy match for a different postcode.
        if ('${attrs['detail']}'.trim() != plz) {
          continue;
        }
        final lat = double.tryParse('${attrs['lat']}');
        final lon = double.tryParse('${attrs['lon']}');
        if (_validPoint(lat, lon)) {
          return GeoPoint(lat!, lon!);
        }
      }
      throw const LookupFailure(
        'Keine genaue Übereinstimmung für die Postleitzahl gefunden',
      );
    } catch (e) {
      throw LookupFailure(
        'Die PLZ $plz konnte nicht lokalisiert werden.',
        'api3.geo.admin.ch: $e',
      );
    }
  }

  static bool _validPoint(double? lat, double? lon) =>
      lat != null &&
      lon != null &&
      lat.isFinite &&
      lon.isFinite &&
      lat.abs() <= 90 &&
      lon.abs() <= 180;

  /// Fetch every official sub-area having this four-digit postcode.
  static Future<Map> fetchBoundary(String plz, http.Client client) async {
    final uri = Uri.https(
      'api3.geo.admin.ch',
      '/rest/services/ech/MapServer/find',
      {
        'layer': 'ch.swisstopo-vd.ortschaftenverzeichnis_plz',
        'searchField': 'plz',
        'searchText': plz,
        'contains': 'false',
        'returnGeometry': 'true',
        'geometryFormat': 'geojson',
        'sr': '4326',
      },
    );
    try {
      final response = await client
          .get(uri)
          .timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) {
        throw LookupFailure('HTTP ${response.statusCode}');
      }
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      if (data is! Map) {
        throw const LookupFailure('Ungültige Antwort zu den PLZ-Grenzen.');
      }
      return data;
    } on LookupFailure {
      rethrow;
    } catch (e) {
      throw LookupFailure(
        'Die Grenze für die PLZ $plz konnte nicht geladen werden.',
        'api3.geo.admin.ch: $e',
      );
    }
  }
}
