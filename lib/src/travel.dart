part of '../main.dart';

/// Coordinates from the timetable or the local stop register.
class StationCandidate {
  final String id;
  final String name;
  final GeoPoint point;
  final bool rail;

  const StationCandidate(this.id, this.name, this.point, {this.rail = false});
}

class TravelInfo {
  final String origin;
  final String destination;
  final DateTime departureUtc;
  final DateTime arrivalUtc;
  final int transfers;
  final GeoPoint? stop;
  final bool verified;

  const TravelInfo({
    required this.origin,
    required this.destination,
    required this.departureUtc,
    required this.arrivalUtc,
    required this.transfers,
    required this.stop,
    required this.verified,
  });

  // Clock readings for display only. Compare the actual UTC instants when
  // sorting or computing durations, even on the night the clocks change.
  DateTime get departure => swissTime(departureUtc);
  DateTime get arrival => swissTime(arrivalUtc);

  static DateTime swissTime(DateTime instant) {
    final utc = instant.toUtc();
    // Current Swiss summer time starts and ends at 01:00 UTC on the last
    // Sunday of March and October, respectively.
    DateTime change(int month) {
      final last = DateTime.utc(utc.year, month + 1, 0, 1);
      return last.subtract(Duration(days: last.weekday % 7));
    }

    final summer = !utc.isBefore(change(3)) && utc.isBefore(change(10));
    return utc.add(Duration(hours: summer ? 2 : 1));
  }

  int get minutes =>
      (arrivalUtc.difference(departureUtc).inSeconds / 60).ceil();

  String get label {
    final h = minutes ~/ 60;
    final m = minutes % 60;
    return h == 0 ? '$m min' : '$h h ${m.toString().padLeft(2, '0')} min';
  }
}

/// Requests are throttled by the same limiter as boundary and place queries.
class TravelService {
  final http.Client client;
  final Future<PostcodeArea> Function(String) areaFor;
  final Future<GeoPoint> Function(String, bool) locate;
  final Future<T> Function<T>(Future<T> Function() operation) request;
  final Future<List<StationCandidate>> Function(PostcodeArea)? stationsFor;
  final Duration timeLimit;
  final DateTime Function() now;

  TravelService({
    required this.client,
    required this.areaFor,
    required this.locate,
    required this.request,
    this.stationsFor,
    this.timeLimit = const Duration(seconds: 24),
    this.now = DateTime.now,
  });

  Future<TravelInfo> travel(String start, PlzEntry entry) =>
      _TripSearch(this, start.trim(), entry).run();
}

class _TripSearch {
  final TravelService service;
  final String start;
  final PlzEntry entry;
  final _clock = Stopwatch()..start();
  final _notes = <String>[];
  final _stops = <String, StationCandidate>{};
  final _seenIds = <String>{};
  final _targets = <String>{};
  late final _earliest = service.now().toUtc().subtract(
    const Duration(minutes: 1),
  );
  int _calls = 0;
  bool _throttled = false;
  TravelInfo? _best;
  TravelInfo? _unverified;
  PostcodeArea? _area;

  _TripSearch(this.service, this.start, this.entry);

  Duration _budget(int seconds) {
    final left = service.timeLimit - _clock.elapsed;
    if (left <= Duration.zero) {
      throw TimeoutException('Zeitlimit der ÖV-Suche erreicht.');
    }
    final cap = Duration(seconds: seconds);
    return left < cap ? left : cap;
  }

  bool get _canQuery =>
      !_throttled && _calls < 7 && _clock.elapsed < service.timeLimit;

  Future<Map> _get(String endpoint, Map<String, dynamic> query) async {
    if (!_canQuery) {
      throw const LookupFailure('Keine weitere Fahrplanabfrage möglich.');
    }
    _calls++;
    final uri = Uri.https('transport.opendata.ch', '/v1/$endpoint', query);
    final cap = _budget(9);
    final deadline = _clock.elapsed + cap;
    final response = await service
        .request(() {
          // The request may have spent time in a shared queue.
          final left = deadline - _clock.elapsed;
          if (left <= Duration.zero) {
            throw TimeoutException('Fahrplanabfrage abgelaufen.');
          }
          final remaining = _budget(8);
          return service.client
              .get(uri)
              .timeout(left < remaining ? left : remaining);
        })
        .timeout(cap);
    if (response.statusCode != 200) {
      _throttled = response.statusCode == 429 || _throttled;
      throw LookupFailure('HTTP ${response.statusCode}');
    }
    final data = jsonDecode(utf8.decode(response.bodyBytes));
    if (data is! Map) {
      throw const LookupFailure('Ungültige Fahrplanantwort.');
    }
    return data;
  }

  Future<PostcodeArea?> _boundary() async {
    try {
      return await service.areaFor(entry.plz).timeout(_budget(8));
    } catch (error) {
      _notes.add('PLZ-Grenze: $error');
      return null;
    }
  }

  Future<TravelInfo> run() async {
    final names = entry.destinations.where((s) => s.trim().isNotEmpty).toList();
    if (start.isEmpty || names.isEmpty) {
      throw const LookupFailure('Start- oder Zielort fehlt.');
    }

    // The timetable is independent of the place search. A failed boundary
    // lookup still permits a visibly unverified result from a named stop.
    final boundary = _boundary();
    final first = _routes(names.first);
    _area = await boundary;
    final area = _area;
    if (area != null && _canQuery) {
      final stations = service.stationsFor;
      if (stations != null) {
        try {
          final local = await stations(area).timeout(_budget(3));
          for (final stop in local) {
            if (area.contains(stop.point)) {
              _stops[stop.id] = stop;
            }
          }
        } catch (error) {
          _notes.add('Haltestellenverzeichnis: $error');
        }
      }
    }
    // A named response may contain only a stop ID. Resolve it using the
    // same local register as the subsequent stop-specific queries.
    _consider(await first);
    if (area != null && _canQuery) {
      // Compare a small selection, including a different locality when
      // possible. Exact stop IDs avoid falling back to the city's main station.
      if (_stops.isEmpty && _best == null) {
        await _locations({'query': names.first});
      }
      await _tryStations(area);
      if (_best == null) {
        for (final point in area.insidePoints.take(2)) {
          if (!_canQuery) break;
          await _locations({
            'x': point.lat.toStringAsFixed(6),
            'y': point.lon.toStringAsFixed(6),
          });
          await _tryStations(area);
          if (_best != null) break;
        }
      }
    }

    if (_best == null && (_unverified == null || area != null)) {
      for (final name in names.skip(1).take(2)) {
        if (!_canQuery) break;
        _consider(await _routes(name));
        if (_best != null || (area == null && _unverified != null)) break;
      }
    }
    if (_best == null && _unverified == null && _canQuery) {
      try {
        final point = await service
            .locate(entry.plz, entry.kantone.contains('FL'))
            .timeout(_budget(5));
        if (_canQuery && (area == null || area.contains(point))) {
          _consider(await _routes('${point.lat},${point.lon}'));
        }
      } catch (error) {
        _notes.add('PLZ-Suche: $error');
      }
    }
    final answer = _best ?? _unverified;
    if (answer != null) return answer;
    final late = _clock.elapsed >= service.timeLimit;
    throw LookupFailure(
      late
          ? 'Die ÖV-Suche hat zu lange gedauert. Bitte erneut versuchen.'
          : _throttled
          ? 'Zu viele Fahrplanabfragen. Bitte später erneut versuchen.'
          : 'Keine passende Verbindung zur PLZ ${entry.plz} gefunden.',
      _notes.join('\n'),
    );
  }

  Future<void> _locations(Map<String, String> query) async {
    if (!_canQuery) return;
    try {
      final data = await _get('locations', {...query, 'type': 'station'});
      final stations = data['stations'];
      if (stations is! List) return;
      for (final station in stations.whereType<Map>()) {
        final id = _id(station);
        final name = _name(station);
        final point = _point(station);
        if (id == null ||
            name == null ||
            point == null ||
            station['type'] == 'refine' ||
            !_area!.contains(point)) {
          continue;
        }
        _stops[id] = StationCandidate(
          id,
          name,
          point,
          rail: station['icon'] == 'train',
        );
      }
    } catch (error) {
      _notes.add('Haltestellensuche: $error');
    }
  }

  Future<void> _tryStations(PostcodeArea area) async {
    if (!_canQuery || _stops.isEmpty) return;
    final names = entry.orte.map((e) => e.toLowerCase()).toSet();
    int rank(StationCandidate s) {
      final n = s.name.toLowerCase();
      return (s.rail ? 100 : 0) +
          (names.contains(n) ? 70 : 0) +
          (names.contains(n.split(',').first) ? 20 : 0) +
          (RegExp(
                r'\b(bahnhof|gare|stazione|zentrum|centre|centro|dorf|village)\b',
              ).hasMatch(n)
              ? 40
              : 0);
    }

    double offset(StationCandidate s) =>
        (s.point.lat - (area.south + area.north) / 2).abs() +
        (s.point.lon - (area.east + area.west) / 2).abs() * 0.68;
    final ordered =
        _stops.values
            .where((s) => !_seenIds.contains(s.id) && !_targets.contains(s.id))
            .toList()
          ..sort((a, b) {
            final score = rank(b).compareTo(rank(a));
            return score != 0 ? score : offset(a).compareTo(offset(b));
          });
    final selected = <StationCandidate>[];
    final points = [if (_best?.stop != null) _best!.stop!];
    for (final stop in ordered) {
      if (points.any(
        (p) =>
            (p.lat - stop.point.lat).abs() < 0.002 &&
            (p.lon - stop.point.lon).abs() < 0.003,
      )) {
        continue;
      }
      selected.add(stop);
      points.add(stop.point);
      if (selected.length == 2) break;
    }
    if (selected.isEmpty && ordered.isNotEmpty && _best == null) {
      selected.add(ordered.first);
    }
    final batches = await Future.wait(selected.map((s) => _routes(s.id)));
    for (final batch in batches) {
      _consider(batch);
    }
  }

  Future<List<Map>> _routes(String target) async {
    if (!_canQuery || !_targets.add(target)) return [];
    try {
      final data = await _get('connections', {
        'from': start,
        'to': target,
        'limit': '4',
        // Avoid downloading every intermediate stop on every line.
        'fields[]': const [
          'connections/from',
          'connections/to',
          'connections/transfers',
          'connections/duration',
          'connections/cancelled',
          'connections/sections/arrival',
          'connections/sections/journey/name',
          'connections/sections/walk',
          'connections/sections/journey/cancelled',
        ],
      });
      final rows = data['connections'];
      if (rows is List && rows.isNotEmpty) {
        return rows.whereType<Map>().toList();
      }
      _notes.add('$target: keine Verbindung.');
    } catch (error) {
      _notes.add('$target: $error');
    }
    return [];
  }

  void _consider(List<Map> rows) {
    for (final row in rows) {
      final route = _parse(row);
      if (route == null || route.departureUtc.isBefore(_earliest)) continue;
      if (route.verified) {
        if (_better(route, _best)) _best = route;
      } else if (_better(route, _unverified)) {
        _unverified = route;
      }
    }
  }

  static bool _better(TravelInfo a, TravelInfo? b) =>
      b == null ||
      a.arrivalUtc.isBefore(b.arrivalUtc) ||
      (a.arrivalUtc == b.arrivalUtc &&
          (a.transfers < b.transfers ||
              (a.transfers == b.transfers && a.minutes < b.minutes)));

  static String? _id(Map station) {
    final id = station['id']?.toString().trim();
    return id == null || id.isEmpty || id == '0' ? null : id;
  }

  static String? _name(Map station) {
    final name = station['name']?.toString().trim();
    return name == null || name.isEmpty ? null : name;
  }

  static GeoPoint? _point(Map station) {
    final coords = station['coordinate'] ?? station['coordinates'];
    if (coords is! Map) return null;
    // The transport API's x is latitude and y longitude, unlike GeoJSON.
    final lat = double.tryParse('${coords['x']}');
    final lon = double.tryParse('${coords['y']}');
    if (lat == null ||
        lon == null ||
        !lat.isFinite ||
        !lon.isFinite ||
        lat.abs() > 90 ||
        lon.abs() > 180 ||
        (lat == 0 && lon == 0)) {
      return null;
    }
    return GeoPoint(lat, lon);
  }

  static DateTime? _time(Map checkpoint, String key) {
    DateTime? parsed(Object? value) {
      if (value is! String) return null;
      final t = DateTime.tryParse(value);
      return t != null && t.isUtc ? t : null;
    }

    final prediction = checkpoint['prognosis'];
    if (prediction is Map) {
      final realtime = parsed(prediction[key]);
      if (realtime != null) return realtime;
    }
    final iso = parsed(checkpoint[key]);
    if (iso != null) return iso;
    final raw = int.tryParse('${checkpoint['${key}Timestamp']}');
    if (raw == null || raw < 0 || raw > 253402300799) return null;
    return DateTime.fromMillisecondsSinceEpoch(raw * 1000, isUtc: true);
  }

  TravelInfo? _parse(Map row) {
    final from = row['from'];
    final to = row['to'];
    if (from is! Map || to is! Map || row['cancelled'] == true) return null;
    // A coordinate or address may have a final walking leg that starts
    // OUTSIDE the drawn postcode. Only the last ride's actual stop counts.
    final sections = row['sections'];
    final legs = sections is List
        ? sections.whereType<Map>().toList()
        : <Map>[];
    final rides = legs.where((s) => s['journey'] is Map).toList();
    if (rides.any((s) => s['journey']['cancelled'] == true)) return null;
    if (legs.isNotEmpty && rides.isEmpty) return null;
    final last = rides.isEmpty ? to : rides.last['arrival'];
    if (last is! Map) return null;
    final station = last['station'] ?? last['location'];
    if (station is! Map) return null;
    final id = _id(station);
    // Without sections, an address alone is no evidence of an ÖV stop.
    if (rides.isEmpty && id == null) return null;
    if (id != null) _seenIds.add(id);
    final known = _stops[id];
    final name = _name(station) ?? known?.name;
    if (name == null) return null;
    final point = _point(station) ?? known?.point;
    if (_area != null && point != null && !_area!.contains(point)) {
      _notes.add('$name liegt ausserhalb der PLZ ${entry.plz}.');
      return null;
    }
    final startStation = from['station'] ?? from['location'];
    final origin = startStation is Map ? _name(startStation) ?? start : start;
    final departure = _time(from, 'departure');
    if (departure == null) return null;
    var arrival = _time(last, 'arrival');
    final walked = rides.isNotEmpty && !identical(legs.last, rides.last);
    if (arrival == null && !walked) {
      arrival = _time(to, 'arrival');
      final m = RegExp(r'^(\d+)d(\d+):(\d+):(\d+)$')
          .firstMatch('${row['duration']}');
      if (arrival == null && m != null) {
        final values = [for (var i = 1; i <= 4; i++) int.tryParse(m[i]!)];
        if (values.any((v) => v == null || v > 999)) return null;
        arrival = departure.add(
          Duration(
            days: values[0]!,
            hours: values[1]!,
            minutes: values[2]!,
            seconds: values[3]!,
          ),
        );
      }
    }
    if (arrival == null || !arrival.isAfter(departure)) return null;
    final transfers = int.tryParse('${row['transfers']}');
    return TravelInfo(
      origin: origin,
      destination: name,
      departureUtc: departure,
      arrivalUtc: arrival,
      transfers: transfers != null && transfers >= 0
          ? transfers
          : max(0, rides.length - 1),
      stop: point,
      verified: _area != null && point != null,
    );
  }
}
