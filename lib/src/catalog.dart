part of '../main.dart';

/// One row of the CSV (PLZ, Ort, Gemeinde, Kanton).
class PlzRow {
  final String plz;
  final String ort;
  final String gemeinde;
  final String kanton;

  const PlzRow(this.plz, this.ort, this.gemeinde, this.kanton);
}

/// One four-digit PLZ, retaining every associated locality and municipality.
class PlzEntry {
  final String plz;
  final List<String> orte;
  final List<String> gemeinden;
  final List<String> kantone;

  PlzEntry._(
    this.plz,
    List<String> orte,
    List<String> gemeinden,
    List<String> kantone,
  ) : orte = List.unmodifiable(orte),
      gemeinden = List.unmodifiable(gemeinden),
      kantone = List.unmodifiable(kantone);

  String get summary =>
      orte.length <= 2 ? ort : '${orte.first} +${orte.length - 1}';
  String get ort => orte.join(', ');
  String get gemeinde => gemeinden.join(', ');
  String get kanton => kantone.join(', ');

  // Timetable searches must receive individual names, never the joined label.
  List<String> get destinations => {...orte, ...gemeinden}.toList();

  static Map<String, PlzEntry> groupRows(Iterable<PlzRow> rows) {
    final places = <String, Set<String>>{};
    final municipalities = <String, Set<String>>{};
    final cantons = <String, Set<String>>{};
    for (final row in rows) {
      places.putIfAbsent(row.plz, () => <String>{}).add(row.ort);
      municipalities.putIfAbsent(row.plz, () => <String>{}).add(row.gemeinde);
      cantons.putIfAbsent(row.plz, () => <String>{}).add(row.kanton);
    }
    return {
      for (final plz in places.keys)
        plz: PlzEntry._(
          plz,
          places[plz]!.toList(),
          municipalities[plz]!.toList(),
          cantons[plz]!.toList(),
        ),
    };
  }
}

/// A row in the history, remembering in which draw it was added.
class HistoryEntry {
  final PlzEntry row;
  final int draw;

  const HistoryEntry(this.row, this.draw);
}

////////////////////////////////////////////////////////////////////////////////
// PLZ CATALOGUE (bundled fallback, saved update, manual Swisstopo update)
////////////////////////////////////////////////////////////////////////////////

class PlzCatalog {
  static final bundledDate = DateTime.utc(2026, 12, 1);
  static const bundledChecksum =
      'f3721a7dd58ffaf397b412cdfdfaf01d523e33ce9ffc5564b8174a89af3515bc';

  static const _cantons = {
    'AG',
    'AI',
    'AR',
    'BE',
    'BL',
    'BS',
    'FR',
    'GE',
    'GL',
    'GR',
    'JU',
    'LU',
    'NE',
    'NW',
    'OW',
    'SG',
    'SH',
    'SO',
    'SZ',
    'TG',
    'TI',
    'UR',
    'VD',
    'VS',
    'ZG',
    'ZH',
    'FL',
  };

  final List<PlzRow> rows;
  final DateTime? published;
  final String? archiveSha256;
  final String rowsSha256;

  PlzCatalog._(List<PlzRow> values, this.published, this.archiveSha256)
    : rows = List.unmodifiable(values),
      rowsSha256 = _rowsHash(values);

  String get label {
    final date = published;
    if (date == null) {
      return 'Datenstand: mitgelieferte Liste';
    }
    return 'Datenstand: '
        '${date.day.toString().padLeft(2, '0')}.'
        '${date.month.toString().padLeft(2, '0')}.${date.year}';
  }

  factory PlzCatalog.fromBundledCsv(String raw) {
    return PlzCatalog._(
      _parseCsv(raw, official: false),
      bundledDate,
      bundledChecksum,
    );
  }

  factory PlzCatalog.fromSwisstopoCsv(
    String raw, {
    required DateTime published,
    required String archiveSha256,
  }) {
    return PlzCatalog._(
      _parseCsv(raw, official: true),
      published,
      archiveSha256,
    );
  }

  PlzCatalog withVersion(DateTime date, String checksum) =>
      PlzCatalog._(rows, date, checksum);

  static List<List<String>> _values(List<PlzRow> rows) =>
      rows.map((r) => [r.plz, r.ort, r.gemeinde, r.kanton]).toList();

  static String _rowsHash(List<PlzRow> rows) {
    // Row order is irrelevant; all four fields and repeated rows matter.
    final keys = _values(rows).map(jsonEncode).toList()..sort();
    return sha256.convert(utf8.encode(jsonEncode(keys))).toString();
  }

  static void _validateRow(PlzRow row) {
    if (!RegExp(r'^[1-9]\d{3}$').hasMatch(row.plz) ||
        row.ort.isEmpty ||
        row.gemeinde.isEmpty ||
        !_cantons.contains(row.kanton)) {
      throw const LookupFailure(
        'Die PLZ-Liste enthält einen ungültigen Eintrag.',
      );
    }
  }

  static void _validateComplete(List<PlzRow> rows) {
    // Reject an error page or a truncated directory rather than saving it.
    if (rows.length < 3000 || rows.map((r) => r.plz).toSet().length < 2500) {
      throw const LookupFailure(
        'Die neue PLZ-Liste ist unvollständig oder hat ein unerwartetes Format.',
      );
    }
  }

  static List<PlzRow> _parseCsv(String raw, {required bool official}) {
    final text = raw.replaceFirst('\uFEFF', '');
    final table = CsvToListConverter(
      fieldDelimiter: official ? ';' : ',',
      eol: text.contains('\r\n') ? '\r\n' : '\n',
      shouldParseNumbers: false,
    ).convert(text);
    if (table.isEmpty) {
      throw const LookupFailure('Die PLZ-Datei ist leer.');
    }
    final headers = table.first.map((v) => '$v'.trim()).toList();
    final wanted = official
        ? ['PLZ4', 'Ortschaftsname', 'Gemeindename', 'Kantonskürzel', 'BFS-Nr']
        : ['PLZ', 'Ort', 'Gemeinde', 'Kanton'];
    final columns = wanted.map(headers.indexOf).toList();
    if (columns.contains(-1)) {
      throw LookupFailure(
        'Die PLZ-Datei hat ein unerwartetes Format.',
        'Benötigte Spalten: ${wanted.join(', ')}.',
      );
    }
    final lastColumn = columns.reduce(max);
    final rows = <PlzRow>[];
    final seen = <String>{};
    for (final cells in table.skip(1)) {
      if (cells.every((v) => '$v'.trim().isEmpty)) {
        continue;
      }
      if (cells.length <= lastColumn) {
        throw const LookupFailure(
          'Die PLZ-Datei enthält eine unvollständige Zeile.',
        );
      }
      String field(int i) => '${cells[columns[i]]}'.trim();
      var canton = field(3);
      if (official && canton.isEmpty) {
        final bfs = int.tryParse(field(4));
        // Swisstopo leaves the canton empty for Liechtenstein.
        if (bfs != null && bfs >= 7001 && bfs <= 7011) {
          canton = 'FL';
        }
      }
      final row = PlzRow(field(0), field(1), field(2), canton);
      _validateRow(row);
      final key = jsonEncode([row.plz, row.ort, row.gemeinde, row.kanton]);
      // ZIP6 subdivisions can project to the same four displayed fields.
      // Distinct villages, municipalities and cantons are all retained.
      if (!official || seen.add(key)) {
        rows.add(row);
      }
    }
    _validateComplete(rows);
    return rows;
  }

  Map<String, Object?> toJson() => {
    'format': 1,
    'published': published?.toUtc().toIso8601String(),
    'archiveSha256': archiveSha256,
    'rowsSha256': rowsSha256,
    'rows': _values(rows),
  };

  factory PlzCatalog.fromJson(Map data) {
    final rawRows = data['rows'];
    final date = DateTime.tryParse('${data['published']}');
    final checksum = '${data['archiveSha256']}';
    if (data['format'] != 1 ||
        rawRows is! List ||
        date == null ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(checksum)) {
      throw const FormatException('Ungültige gespeicherte PLZ-Daten');
    }
    final rows = <PlzRow>[];
    for (final values in rawRows) {
      if (values is! List ||
          values.length != 4 ||
          values.any((v) => v is! String)) {
        throw const FormatException('Ungültiger gespeicherter PLZ-Eintrag');
      }
      final row = PlzRow(values[0], values[1], values[2], values[3]);
      _validateRow(row);
      rows.add(row);
    }
    _validateComplete(rows);
    final result = PlzCatalog._(rows, date, checksum);
    if (result.rowsSha256 != data['rowsSha256']) {
      throw const FormatException(
        'Die gespeicherten PLZ-Daten sind beschädigt',
      );
    }
    return result;
  }
}

class PlzCatalogStore {
  final Future<Directory> Function() directory;

  PlzCatalogStore(this.directory);

  Future<File> _file() async {
    final folder = await directory();
    return File.fromUri(folder.uri.resolve('plzbingo_plz_v1.json'));
  }

  Future<PlzCatalog?> read() async {
    try {
      final file = await _file();
      if (!await file.exists() || await file.length() > 4 * 1024 * 1024) {
        return null;
      }
      final data = jsonDecode(await file.readAsString());
      return data is Map ? PlzCatalog.fromJson(data) : null;
    } catch (_) {
      // An optional cache must never prevent the bundled list from loading.
      return null;
    }
  }

  Future<void> write(PlzCatalog catalog) async {
    final file = await _file();
    final temporary = File('${file.path}.tmp');
    try {
      await file.parent.create(recursive: true);
      await temporary.writeAsString(jsonEncode(catalog.toJson()), flush: true);
      // Android: atomically replace the one file containing data AND version.
      // The old file is never deleted before the new file is safely written.
      await temporary.rename(file.path);
    } finally {
      try {
        if (await temporary.exists()) {
          await temporary.delete();
        }
      } catch (_) {
        // A leftover temporary file is ignored on the next start.
      }
    }
  }
}

class _RemotePlzVersion {
  final Uri uri;
  final DateTime published;
  final String checksum;

  _RemotePlzVersion(this.uri, this.published, this.checksum);

  factory _RemotePlzVersion.fromJson(Map data) {
    final assets = data['assets'];
    final properties = data['properties'];
    final published = properties is Map
        ? DateTime.tryParse('${properties['datetime']}')
        : null;
    if (assets is! Map || published == null) {
      throw const LookupFailure(
        'Die Versionsangaben zur PLZ-Liste sind ungültig.',
      );
    }
    for (final entry in assets.entries) {
      final asset = entry.value;
      if (!'${entry.key}'.endsWith('_4326.csv.zip') || asset is! Map) {
        continue;
      }
      final uri = Uri.tryParse('${asset['href']}');
      final hash = '${asset['file:checksum']}'.toLowerCase();
      if (uri == null ||
          uri.scheme != 'https' ||
          uri.host != 'data.geo.admin.ch' ||
          uri.userInfo.isNotEmpty ||
          !RegExp(r'^1220[a-f0-9]{64}$').hasMatch(hash)) {
        throw const LookupFailure(
          'Der PLZ-Download konnte nicht geprüft werden.',
        );
      }
      // STAC uses a multihash: 0x12 = SHA-256, 0x20 = 32 bytes.
      return _RemotePlzVersion(uri, published, hash.substring(4));
    }
    throw const LookupFailure('Die aktuelle PLZ-Datei wurde nicht gefunden.');
  }
}

class PlzCatalogUpdate {
  final PlzCatalog catalog;
  final bool changed;

  const PlzCatalogUpdate(this.catalog, this.changed);
}

class PlzCatalogUpdater {
  static final metadataUri = Uri.https(
    'data.geo.admin.ch',
    '/api/stac/v1/collections/ch.swisstopo-vd.ortschaftenverzeichnis_plz/'
        'items/ortschaftenverzeichnis_plz',
  );
  final PlzCatalogStore store;

  PlzCatalogUpdater(this.store);

  Future<PlzCatalogUpdate> check(
    PlzCatalog current, {
    http.Client? client,
    void Function(String)? onProgress,
  }) async {
    final connection = client ?? http.Client();
    try {
      onProgress?.call('Prüfe den aktuellen PLZ-Datenstand …');
      final response = await connection
          .get(
            metadataUri,
            headers: {
              'Accept': 'application/json',
              'Cache-Control': 'no-cache',
            },
          )
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        throw LookupFailure(
          'Der PLZ-Datenstand konnte nicht abgerufen werden.',
          'PLZ-Server: HTTP ${response.statusCode}',
        );
      }
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      if (data is! Map) {
        throw const LookupFailure('Ungültige Versionsangaben zur PLZ-Liste.');
      }
      final version = _RemotePlzVersion.fromJson(data);
      final previousDate = current.published;
      if (previousDate != null && version.published.isBefore(previousDate)) {
        throw const LookupFailure(
          'Der Server liefert gerade einen älteren Datenstand. Bitte später erneut versuchen.',
        );
      }
      if (current.archiveSha256 == version.checksum) {
        // The archive is unchanged: never download it again just to compare.
        if (previousDate == version.published) {
          return PlzCatalogUpdate(current, false);
        }
        final confirmed = current.withVersion(
          version.published,
          version.checksum,
        );
        await store.write(confirmed);
        return PlzCatalogUpdate(confirmed, false);
      }

      onProgress?.call('Lade die aktuelle PLZ-Liste …');
      final download = await connection
          .get(version.uri, headers: {'Cache-Control': 'no-cache'})
          .timeout(const Duration(seconds: 40));
      if (download.statusCode != 200) {
        throw LookupFailure(
          'Die PLZ-Liste konnte nicht heruntergeladen werden.',
          'PLZ-Server: HTTP ${download.statusCode}',
        );
      }
      final bytes = download.bodyBytes;
      if (bytes.isEmpty ||
          bytes.length > 5 * 1024 * 1024 ||
          sha256.convert(bytes).toString() != version.checksum) {
        throw const LookupFailure(
          'Der PLZ-Download ist unvollständig oder stimmt nicht mit der Prüfsumme überein.',
        );
      }
      onProgress?.call('Prüfe und speichere die neue PLZ-Liste …');
      final archive = ZipDecoder().decodeBytes(bytes, verify: true);
      final csvFiles = archive.files
          .where(
            (file) => file.isFile && file.name.toLowerCase().endsWith('.csv'),
          )
          .toList();
      if (csvFiles.length != 1 || csvFiles.single.size > 8 * 1024 * 1024) {
        throw const LookupFailure(
          'Das PLZ-Archiv hat ein unerwartetes Format.',
        );
      }
      final csvBytes = csvFiles.single.readBytes();
      if (csvBytes == null || csvBytes.isEmpty) {
        throw const LookupFailure('Die neue PLZ-Datei ist leer.');
      }
      final updated = PlzCatalog.fromSwisstopoCsv(
        utf8.decode(csvBytes),
        published: version.published,
        archiveSha256: version.checksum,
      );
      // Only a complete, validated and successfully saved list reaches the UI.
      await store.write(updated);
      return PlzCatalogUpdate(
        updated,
        updated.rowsSha256 != current.rowsSha256,
      );
    } finally {
      if (client == null) {
        connection.close();
      }
    }
  }
}
