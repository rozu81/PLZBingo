part of '../main.dart';

enum PlaceKind { hotel, restaurant, bar }

class Place {
  // OSM node, way and relation IDs occupy separate number spaces.
  final String id;
  final String name;
  final GeoPoint point;
  final Set<PlaceKind> kinds;
  final String? address;
  final String? openingHours;
  final String? phone;
  final Uri? website;

  const Place({
    required this.id,
    required this.name,
    required this.point,
    required this.kinds,
    this.address,
    this.openingHours,
    this.phone,
    this.website,
  });
}

class PlaceInfo {
  final List<Place> hotels;
  final List<Place> restaurants;
  final List<Place> bars;
  final String plz;
  final String? warning;

  const PlaceInfo(
    this.hotels,
    this.restaurants,
    this.bars, {
    required this.plz,
    this.warning,
  });
}

class PlacesService {
  final http.Client client;
  final Future<T> Function<T>(Future<T> Function() operation) request;

  const PlacesService({required this.client, required this.request});

  static const _host = 'overpass.private.coffee';
  static const _budget = Duration(seconds: 25);

  Future<PlaceInfo> places(PostcodeArea area) async {
    final bounds = area.overpassBounds;
    final query =
        '[out:json][timeout:10];('
        'nwr["tourism"~"^(hotel|guest_house|hostel|motel)\$"]$bounds;'
        'nwr["amenity"~"^(restaurant|bar|pub)\$"]$bounds;'
        ');out body center;';
    final clock = Stopwatch()..start();
    final uri = Uri.https(_host, '/api/interpreter');
    try {
      final response = await request(() => _send(uri, query, clock))
          .timeout(_budget);
      if (response.statusCode == 429 || response.statusCode == 503) {
        throw const LookupFailure(
          'Der Suchdienst ist ausgelastet. Bitte später erneut versuchen.',
        );
      }
      if (response.statusCode != 200) {
        throw LookupFailure('HTTP ${response.statusCode}');
      }
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      if (data is! Map || data['elements'] is! List) {
        throw const LookupFailure('Ungültige Liste von Betrieben.');
      }
      final elements = data['elements'] as List;
      final remark = data['remark']?.toString().trim() ?? '';
      return _readPlaces(
        elements,
        area,
        warning: remark.isEmpty
            ? null
            : 'Die Liste ist unvollständig. Es können Betriebe fehlen.',
      );
    } catch (error) {
      if (error is LookupFailure &&
          error.message.startsWith('Der Suchdienst ist ausgelastet')) {
        rethrow;
      }
      throw LookupFailure(
        'Der Suchdienst ist derzeit nicht verfügbar. Bitte erneut versuchen.',
        '$_host: $error',
      );
    }
  }

  // POST keeps geographic queries out of request URLs. Never retry on
  // another community server, including on quota or overload errors.
  Future<http.Response> _send(Uri uri, String data, Stopwatch clock) async {
    final left = _budget - clock.elapsed;
    if (left <= Duration.zero) {
      throw TimeoutException('Suchzeit abgelaufen');
    }
    const limit = Duration(seconds: 20);
    final cancel = Completer<void>();
    final query =
        http.AbortableRequest('POST', uri, abortTrigger: cancel.future)
          ..headers['User-Agent'] = _appUserAgent
          ..headers['Content-Type'] =
              'application/x-www-form-urlencoded; charset=utf-8'
          ..body = 'data=${Uri.encodeQueryComponent(data)}';
    try {
      return await client
          .send(query)
          .then(http.Response.fromStream)
          .timeout(left < limit ? left : limit);
    } on TimeoutException {
      cancel.complete();
      rethrow;
    }
  }

  static PlaceInfo _readPlaces(
    List elements,
    PostcodeArea area, {
    String? warning,
  }) {
    final seen = <String>{};
    final byName = <String, List<Place>>{};
    for (final element in elements) {
      if (element is! Map || element['tags'] is! Map) {
        continue;
      }
      final tags = element['tags'] as Map;
      final kinds = <PlaceKind>{
        if (const {
          'hotel',
          'guest_house',
          'hostel',
          'motel',
        }.contains(tags['tourism']))
          PlaceKind.hotel,
        if (tags['amenity'] == 'restaurant') PlaceKind.restaurant,
        if (tags['amenity'] == 'bar' || tags['amenity'] == 'pub') PlaceKind.bar,
      };
      if (kinds.isEmpty) {
        continue;
      }

      final center = element['center'];
      final coords = center is Map ? center : element;
      final lat = double.tryParse('${coords['lat']}');
      final lon = double.tryParse('${coords['lon']}');
      if (lat == null || lon == null || !lat.isFinite || !lon.isFinite) {
        continue;
      }
      final point = GeoPoint(lat, lon);
      if (!area.contains(point)) {
        continue;
      }

      String? tag(String key) {
        final value = tags[key];
        return value is String && value.trim().isNotEmpty ? value.trim() : null;
      }

      final postcode = tag('addr:postcode');
      if (postcode != null &&
          RegExp(r'^\d{4}$').hasMatch(postcode) &&
          postcode != area.plz) {
        continue;
      }
      final type = element['type'];
      final osmId = element['id'];
      if (osmId == null || type == null) {
        continue;
      }
      final id = '$type/$osmId';
      if (!seen.add(id)) {
        continue;
      }

      final name = tag('name') ?? tag('brand') ?? tag('name:de');
      final street =
          tag('addr:street') ?? tag('addr:place') ?? tag('addr:housename');
      final number = tag('addr:housenumber');
      final city = tag('addr:city') ?? tag('addr:village');
      final address =
          tag('addr:full') ??
          [
            if (street != null) [street, ?number].join(' '),
            if (city != null) '${area.plz} $city',
          ].join(', ');
      final place = Place(
        id: id,
        point: point,
        name: name ?? '(ohne Namen)',
        kinds: Set.unmodifiable(kinds),
        address: address.isEmpty ? null : address,
        openingHours: tag('opening_hours'),
        phone: tag('contact:phone') ?? tag('phone'),
        website:
            _website(tag('contact:website')) ??
            _website(tag('website')) ??
            _website(tag('url')),
      );
      // Name alone is not an identifier. In particular each unnamed feature
      // and each branch of a chain must retain its own position and details.
      final key = name == null ? id : _normalise(name);
      final candidates = byName.putIfAbsent(key, () => <Place>[]);
      final duplicate = candidates.indexWhere((p) => _samePremises(p, place));
      if (duplicate < 0) {
        candidates.add(place);
      } else {
        candidates[duplicate] = _merge(candidates[duplicate], place);
      }
    }
    final all = byName.values.expand((group) => group).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    List<Place> inCategory(PlaceKind kind) =>
        all.where((place) => place.kinds.contains(kind)).toList();
    return PlaceInfo(
      inCategory(PlaceKind.hotel),
      inCategory(PlaceKind.restaurant),
      inCategory(PlaceKind.bar),
      plz: area.plz,
      warning: warning,
    );
  }

  static String _normalise(String value) =>
      value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  // Only merge a mapped point and a building with matching names, a shared
  // category and a near-identical location. Keep ambiguous cases separate.
  static bool _samePremises(Place a, Place b) {
    if (a.id.startsWith('node/') == b.id.startsWith('node/') ||
        !a.kinds.any(b.kinds.contains)) {
      return false;
    }
    final addressA = a.address;
    final addressB = b.address;
    if (addressA != null &&
        addressB != null &&
        _normalise(addressA) != _normalise(addressB)) {
      return false;
    }
    final sameStreetAddress =
        addressA != null &&
        addressB != null &&
        RegExp(r'\d').hasMatch(addressA.split(',').first) &&
        !RegExp(r'^\d{4} ').hasMatch(addressA);
    final dy = (a.point.lat - b.point.lat) * 111320;
    final dx =
        (a.point.lon - b.point.lon) * 111320 * cos(a.point.lat * pi / 180);
    final maxDistance = sameStreetAddress ? 30.0 : 6.0;
    return dx * dx + dy * dy <= maxDistance * maxDistance;
  }

  static Place _merge(Place a, Place b) {
    final node = a.id.startsWith('node/') ? a : b;
    return Place(
      id: node.id,
      name: node.name,
      point: node.point,
      kinds: Set.unmodifiable({...a.kinds, ...b.kinds}),
      address: a.address ?? b.address,
      openingHours: a.openingHours ?? b.openingHours,
      phone: a.phone ?? b.phone,
      website: a.website ?? b.website,
    );
  }

  static Uri? _website(String? raw) {
    if (raw == null) {
      return null;
    }
    final value = raw.split(';').first.trim();
    final candidate = Uri.tryParse(value);
    if (candidate == null ||
        value.contains('\\') ||
        value.contains(RegExp(r'\s'))) {
      return null;
    }
    final uri = candidate.hasScheme
        ? candidate
        : Uri.tryParse('https://$value');
    if (uri == null ||
        !{'https', 'http'}.contains(uri.scheme) ||
        uri.userInfo.isNotEmpty ||
        !uri.host.contains('.')) {
      return null;
    }
    return uri;
  }
}

String _hoursForDisplay(String raw) {
  if (raw == '24/7') {
    return 'Rund um die Uhr';
  }
  // Translate standard weekday abbreviations, without pretending to evaluate
  // holiday exceptions or free-text rules against the current time.
  const labels = {
    'Tu': 'Di',
    'We': 'Mi',
    'Th': 'Do',
    'Su': 'So',
    'PH': 'Feiertage',
    'off': 'geschlossen',
    'closed': 'geschlossen',
  };
  return raw
      .replaceAllMapped(
        RegExp(r'\b(Tu|We|Th|Su|PH|off|closed)\b'),
        (match) => labels[match[0]]!,
      )
      .replaceAll(RegExp(r';\s*'), '\n');
}

Uri? _phoneUri(String phone) {
  final number = phone
      .split(';')
      .first
      .trim()
      .replaceFirst(RegExp(r'^\+41\s*\(0\)'), '+41')
      .replaceAll(RegExp(r'[\s./()-]'), '');
  if (!RegExp(r'^\+?[0-9]{5,15}$').hasMatch(number)) {
    return null;
  }
  return Uri(scheme: 'tel', path: number);
}

Future<void> _openPlaceContact(BuildContext context, Uri uri) async {
  try {
    if (await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      return;
    }
  } catch (_) {
    // Some devices have no app for phone calls or external links.
  }
  if (!context.mounted) {
    return;
  }
  await showDialog<void>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: const Text('Öffnen nicht möglich'),
      scrollable: true,
      content: SelectableText(uri.scheme == 'tel' ? uri.path : uri.toString()),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog),
          child: const Text('Schliessen'),
        ),
      ],
    ),
  );
}

Future<void> showPlaceDetails(
  BuildContext context,
  Place place, {
  VoidCallback? onMap,
}) async {
  final showMap = await showDialog<bool>(
    context: context,
    builder: (dialog) {
      final theme = Theme.of(dialog);
      final address = place.address;
      final hours = place.openingHours;
      final phone = place.phone;
      final website = place.website;
      final coordinate =
          '${place.point.lat.toStringAsFixed(5)}, '
          '${place.point.lon.toStringAsFixed(5)}';
      Widget detail(IconData icon, String label, String value, [Uri? link]) {
        final line = Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: theme.colorScheme.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 2),
                  if (link == null)
                    SelectableText(value, style: theme.textTheme.bodyMedium)
                  else
                    Text(
                      value,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.primary,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                ],
              ),
            ),
          ],
        );
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: link == null
              ? line
              : InkWell(
                  onTap: () => _openPlaceContact(dialog, link),
                  child: line,
                ),
        );
      }

      return AlertDialog(
        title: Text(place.name),
        scrollable: true,
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (address != null)
                detail(Icons.location_on_outlined, 'Adresse', address)
              else
                detail(Icons.location_on_outlined, 'Koordinaten', coordinate),
              if (hours != null)
                detail(
                  Icons.schedule,
                  'Öffnungszeiten',
                  _hoursForDisplay(hours),
                ),
              if (phone != null)
                detail(
                  Icons.phone_outlined,
                  'Telefon',
                  phone,
                  _phoneUri(phone),
                ),
              if (website != null)
                detail(Icons.open_in_new, 'Webseite', website.host, website),
            ],
          ),
        ),
        actions: [
          if (onMap != null)
            TextButton.icon(
              onPressed: () => Navigator.pop(dialog, true),
              icon: const Icon(Icons.map_outlined),
              label: const Text('Auf Karte anzeigen'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Schliessen'),
          ),
        ],
      );
    },
  );
  if (showMap == true && context.mounted) {
    onMap?.call();
  }
}
