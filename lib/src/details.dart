part of '../main.dart';

class PlaceSheet extends StatefulWidget {
  final PlzEntry entry;
  final String start;
  final LookupServices services;
  const PlaceSheet({
    super.key,
    required this.entry,
    required this.start,
    required this.services,
  });

  @override
  State<PlaceSheet> createState() => _PlaceSheetState();
}

class _PlaceSheetState extends State<PlaceSheet> {
  late Future<PostcodeArea> _area;
  late Future<PlaceInfo> _places;
  late Future<TravelInfo> _travel;
  PlzEntry get entry => widget.entry;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load({bool refresh = false}) {
    _area = widget.services.area(entry.plz);
    _travel = widget.services.travel(widget.start, entry, refresh: refresh);
    _places = widget.services.places(entry.plz, refresh: refresh);
  }

  void _showMap(PostcodeArea area, [Place? selected]) {
    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PostalMapPage(
          area: area,
          selected: selected,
          places: _places,
          travel: _travel,
          onPlace: (context, place) => showPlaceDetails(context, place),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: FractionallySizedBox(
        heightFactor: .92,
        child: FutureBuilder<PostcodeArea>(
          future: _area,
          builder: (context, bounds) => FutureBuilder<TravelInfo>(
            future: _travel,
            builder: (context, route) => ListView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              children: [
                _header(bounds),
                _localities(),
                if (bounds.hasError)
                  _failure(
                    bounds.error,
                    'Die Gebietsgrenze ist nicht verfügbar.',
                    () => setState(() => _load(refresh: true)),
                  ),
                const SizedBox(height: 12),
                _connection(route),
                const SizedBox(height: 18),
                FutureBuilder<PlaceInfo>(
                  future: _places,
                  builder: (context, snapshot) =>
                      _businesses(snapshot, bounds.data, route.data),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(AsyncSnapshot<PostcodeArea> bounds) {
    final area = bounds.data;
    return Row(
      children: [
        Expanded(
          child: Text(
            '${entry.plz}  ·  ${entry.kanton}',
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
        ),
        const SizedBox(width: 6),
        FilledButton.tonalIcon(
          icon: const Icon(Icons.map_outlined, size: 20),
          label: const Text('Karte'),
          onPressed: area == null ? null : () => _showMap(area),
        ),
      ],
    );
  }

  Widget _localities() {
    final theme = Theme.of(context);
    final heading = Text(entry.summary, style: theme.textTheme.titleMedium);
    final multiple = entry.orte.length > 2 || entry.gemeinden.length > 2;
    final municipality = Text(
      '${entry.gemeinden.length == 1 ? 'Gemeinde' : 'Gemeinden'} · ${entry.gemeinde}',
      style: theme.textTheme.bodyMedium?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
    if (!multiple) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [heading, const SizedBox(height: 3), municipality],
      );
    }
    return ExpansionTile(
      title: heading,
      tilePadding: EdgeInsets.zero,
      subtitle: Text(
        '${entry.orte.length} Orte · ${entry.gemeinden.length} ${entry.gemeinden.length == 1 ? 'Gemeinde' : 'Gemeinden'}',
      ),
      childrenPadding: const EdgeInsets.only(bottom: 12),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      expandedAlignment: Alignment.centerLeft,
      children: [
        Text(entry.ort, style: theme.textTheme.bodyMedium),
        const SizedBox(height: 8),
        municipality,
      ],
    );
  }

  Widget _connection(AsyncSnapshot<TravelInfo> snapshot) {
    final busy = snapshot.connectionState != ConnectionState.done;
    final info = snapshot.data;
    void refresh() => setState(() {
      _travel = widget.services.travel(widget.start, entry, refresh: true);
    });
    return Card(
      margin: EdgeInsets.zero,
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 4, 10, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.train_outlined, size: 21),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'ÖV-Verbindung',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (!busy && info != null)
                  IconButton(
                    onPressed: refresh,
                    tooltip: 'Verbindung aktualisieren',
                    icon: const Icon(Icons.refresh, size: 21),
                  )
                else
                  const SizedBox(height: 48),
              ],
            ),
            if (busy)
              _loading('Suche ab ${widget.start} …')
            else if (info == null)
              _failure(snapshot.error, 'Keine Verbindung gefunden.', refresh)
            else
              TravelSummary(info: info, plz: entry.plz),
          ],
        ),
      ),
    );
  }

  Widget _businesses(
    AsyncSnapshot<PlaceInfo> snapshot,
    PostcodeArea? area,
    TravelInfo? route,
  ) {
    void refresh() => setState(() {
      _places = widget.services.places(entry.plz, refresh: true);
    });
    if (snapshot.connectionState != ConnectionState.done) {
      return _loading('Suche Hotels, Restaurants und Bars …');
    }
    final result = snapshot.data;
    if (result == null) {
      if (area == null) return const SizedBox.shrink();
      return _failure(
        snapshot.error,
        'Betriebe konnten nicht geladen werden.',
        refresh,
      );
    }
    final stop = route?.verified == true ? route?.stop : null;
    final empty =
        result.hotels.isEmpty &&
        result.restaurants.isEmpty &&
        result.bars.isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (result.warning != null) Text(result.warning!),
        if (empty)
          Text('In der PLZ ${entry.plz} sind keine Betriebe verzeichnet.'),
        if (empty || result.warning != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: refresh,
              icon: const Icon(Icons.refresh),
              label: const Text('Neu laden'),
            ),
          ),
        if (!empty) ...[
          if (stop != null)
            Text(
              'Luftlinie ab ${route!.destination}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          _category(PlaceKind.hotel, result.hotels, stop, area),
          _category(PlaceKind.restaurant, result.restaurants, stop, area),
          _category(PlaceKind.bar, result.bars, stop, area),
        ],
      ],
    );
  }

  Widget _category(
    PlaceKind kind,
    List<Place> places,
    GeoPoint? stop,
    PostcodeArea? area,
  ) {
    final (name, icon, color) = _PostalMapPageState._categories[kind]!;
    final items =
        [
          for (final place in places)
            (place, stop == null ? null : straightLine(stop, place.point)),
        ]..sort((a, b) {
          final distance = (a.$2 ?? 0).compareTo(b.$2 ?? 0);
          if (distance != 0) return distance;
          return a.$1.name.toLowerCase().compareTo(b.$1.name.toLowerCase());
        });
    return ExpansionTile(
      key: PageStorageKey(kind),
      enabled: items.isNotEmpty,
      tilePadding: EdgeInsets.zero,
      leading: CircleAvatar(
        radius: 16,
        backgroundColor: color,
        child: Icon(icon, color: Colors.white, size: 18),
      ),
      title: Text('$name (${items.length})'),
      children: [
        for (final (place, metres) in items)
          ListTile(
            key: ValueKey(place.id),
            contentPadding: EdgeInsets.zero,
            title: Text(place.name),
            subtitle: place.address == null ? null : Text(place.address!),
            trailing: metres == null ? null : Text(distanceLabel(metres)),
            onTap: () => showPlaceDetails(
              context,
              place,
              onMap: area == null ? null : () => _showMap(area, place),
            ),
          ),
      ],
    );
  }

  Widget _loading(String label) => Row(
    children: [
      const SizedBox.square(
        dimension: 16,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
      const SizedBox(width: 12),
      Expanded(child: Text(label)),
    ],
  );

  Widget _failure(Object? error, String message, VoidCallback retry) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(error is LookupFailure ? error.message : message),
        TextButton.icon(
          onPressed: retry,
          icon: const Icon(Icons.refresh),
          label: const Text('Erneut versuchen'),
        ),
      ],
    );
  }
}

double straightLine(GeoPoint a, GeoPoint b) {
  const r = pi / 180;
  final sinLat = sin((b.lat - a.lat) * r / 2);
  final sinLon = sin((b.lon - a.lon) * r / 2);
  final h = sinLat * sinLat + cos(a.lat * r) * cos(b.lat * r) * sinLon * sinLon;
  return 12742000 * asin(sqrt(h.clamp(0, 1)));
}

String distanceLabel(double metres) => metres.round() < 1000
    ? '${metres.round()} m'
    : '${(metres / 1000).toStringAsFixed(1)} km';

class TravelSummary extends StatelessWidget {
  const TravelSummary({super.key, required this.info, required this.plz});
  final TravelInfo info;
  final String plz;

  static String _two(int value) => value.toString().padLeft(2, '0');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = TravelInfo.swissTime(DateTime.now());
    final changes = info.transfers;
    Widget line(DateTime time, String stop, bool arrival) {
      final otherDay = !DateUtils.isSameDay(time, now);
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${_two(time.hour)}:${_two(time.minute)}',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (otherDay)
                Text(
                  '${_two(time.day)}.${_two(time.month)}.',
                  style: theme.textTheme.labelSmall,
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
            child: Icon(
              arrival ? Icons.circle : Icons.circle_outlined,
              size: 12,
              color: theme.colorScheme.primary,
            ),
          ),
          Expanded(child: Text(stop, style: theme.textTheme.bodyLarge)),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        line(info.departure, info.origin, false),
        const SizedBox(height: 8),
        line(info.arrival, info.destination, true),
        const SizedBox(height: 10),
        Text(
          '${info.label}  ·  ${changes == 0
              ? "Direkt"
              : changes == 1
              ? "1 Umstieg"
              : "$changes Umstiege"}',
          style: theme.textTheme.labelLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        if (!info.verified)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Ob die Haltestelle in der PLZ $plz liegt, liess sich nicht prüfen.',
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
      ],
    );
  }
}
