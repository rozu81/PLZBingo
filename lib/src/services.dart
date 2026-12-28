part of '../main.dart';

/// Keeps the useful error instead of assuming that the phone is offline.
class LookupFailure implements Exception {
  final String message;
  final String details;

  const LookupFailure(this.message, [this.details = '']);

  @override
  String toString() => details.isEmpty ? message : '$message\n$details';
}

class _CacheEntry<T> {
  final Future<T> future;
  final DateTime? expires;

  _CacheEntry(this.future, this.expires);
}

class FutureCache<T> {
  /// null keeps successful results until explicitly refreshed or the app closes.
  final Duration? maxAge;
  final Map<String, _CacheEntry<T>> _entries = {};

  FutureCache({this.maxAge = const Duration(hours: 12)});

  void invalidate(String key) => _entries.remove(key);

  void clear() => _entries.clear();

  Future<T> get(String key, Future<T> Function() create) {
    final now = DateTime.now();
    final old = _entries[key];
    if (old != null && (old.expires == null || now.isBefore(old.expires!))) {
      return old.future;
    }
    final future = Future<T>.sync(create);
    final age = maxAge;
    final entry = _CacheEntry(future, age == null ? null : now.add(age));
    _entries[key] = entry;
    // Observe errors immediately, even if the details panel is not open yet.
    // The original future still delivers its error to its own FutureBuilder.
    unawaited(
      future.then<void>(
        (_) {},
        onError: (Object e, StackTrace s) {
          if (identical(_entries[key], entry)) {
            _entries.remove(key);
          }
        },
      ),
    );
    return future;
  }
}

class RequestQueue {
  RequestQueue([this.limit = 4]) : assert(limit > 0);
  final int limit;
  int _active = 0;
  final Queue<Completer<void>> _waiting = Queue();

  Future<T> run<T>(Future<T> Function() operation) async {
    if (_active >= limit) {
      final turn = Completer<void>();
      _waiting.add(turn);
      await turn.future;
    } else {
      _active++;
    }
    try {
      return await operation();
    } finally {
      if (_waiting.isEmpty) {
        _active--;
      } else {
        _waiting.removeFirst().complete();
      }
    }
  }
}

/// Only boundaries are cached on disk. There are no draw numbers, start
/// locations, dates of play or sequences of results in the cache.
class BoundaryStore {
  final Future<Directory> Function() directory;
  BoundaryStore(this.directory);

  Future<File> _file(String plz) async {
    if (!RegExp(r'^\d{4}$').hasMatch(plz)) throw const FormatException();
    return File.fromUri((await directory()).uri.resolve('plz_areas/$plz.gz'));
  }

  Future<PostcodeArea?> read(String plz, String version) async {
    try {
      final file = await _file(plz);
      if (!await file.exists() || await file.length() > 4000000) return null;
      final saved = jsonDecode(
        utf8.decode(gzip.decode(await file.readAsBytes())),
      );
      if (saved is Map && saved['version'] == version && saved['data'] is Map) {
        return PostcodeArea.fromResponse(plz, saved['data']);
      }
    } catch (_) {
      // Missing, damaged and stale boundaries trigger the same fresh lookup.
    }
    return null;
  }

  Future<void> write(String plz, String version, Map data) async {
    try {
      final file = await _file(plz);
      await file.parent.create(recursive: true);
      final temp = File('${file.path}.tmp');
      await temp.writeAsBytes(
        gzip.encode(
          utf8.encode(jsonEncode({'version': version, 'data': data})),
        ),
        flush: true,
      );
      await temp.rename(file.path);
    } catch (_) {
      // The retrieved area is still usable without a disk cache.
    }
  }
}

class LookupServices {
  final http.Client _client;
  final BoundaryStore _store;
  final _bundled = BundledGeography();
  final _queue = RequestQueue();
  final _placesQueue = RequestQueue(1);
  String _version = PlzCatalog.bundledChecksum;
  final _areas = FutureCache<PostcodeArea>(maxAge: null);
  final _places = FutureCache<PlaceInfo>();
  final _locations = FutureCache<GeoPoint>();
  final _travel = FutureCache<TravelInfo>(maxAge: const Duration(minutes: 1));

  LookupServices({http.Client? client, BoundaryStore? store})
    : _client = client ?? http.Client(),
      _store = store ?? BoundaryStore(getApplicationCacheDirectory);

  void useCatalog(PlzCatalog catalog) {
    final key = catalog.archiveSha256 ?? catalog.rowsSha256;
    if (key == _version) return;
    _version = key;
    _areas.clear();
    _places.clear();
    _locations.clear();
    _travel.clear();
  }

  Future<PostcodeArea> area(String plz) {
    final version = _version;
    return _areas.get(plz, () async {
      if (version == PlzCatalog.bundledChecksum) {
        try {
          return await _bundled.area(plz);
        } catch (_) {
          // A missing packaged area need not prevent a live lookup.
        }
      }
      final stored = await _store.read(plz, version);
      if (stored != null) return stored;
      final data = await _queue.run(
        () => PlaceSearch.fetchBoundary(plz, _client),
      );
      final result = PostcodeArea.fromResponse(plz, data);
      if (_version == version) await _store.write(plz, version, data);
      return result;
    });
  }

  Future<PlaceInfo> places(String plz, {bool refresh = false}) {
    if (refresh) _places.invalidate(plz);
    return _places.get(plz, () async {
      final region = await area(plz);
      return PlacesService(
        client: _client,
        request: _placesQueue.run,
      ).places(region);
    });
  }

  Future<TravelInfo> travel(
    String start,
    PlzEntry entry, {
    bool refresh = false,
  }) {
    final key = jsonEncode([start, entry.plz, entry.destinations]);
    if (refresh) _travel.invalidate(key);
    return _travel.get(
      key,
      () => TravelService(
        client: _client,
        areaFor: area,
        request: _queue.run,
        stationsFor: _bundled.stationsFor,
        locate: (plz, li) => _locations.get(
          plz,
          () => _queue.run(() => PlaceSearch.locate(plz, _client)),
        ),
      ).travel(start, entry),
    );
  }

  void close() => _client.close();
}
