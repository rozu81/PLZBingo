part of '../main.dart';

/// Map of one four-digit postcode. The app reuses the searches already in
/// progress in the detail sheet, including their independent error states.
class PostalMapPage extends StatefulWidget {
  final PostcodeArea area;
  final Future<PlaceInfo> places;
  final Future<TravelInfo> travel;
  final Place? selected;
  final void Function(BuildContext, Place) onPlace;
  final TileProvider? tileProvider;

  const PostalMapPage({
    super.key,
    required this.area,
    required this.places,
    required this.travel,
    required this.onPlace,
    this.selected,
    this.tileProvider,
  });

  @override
  State<PostalMapPage> createState() => _PostalMapPageState();
}

LatLng _mapPoint(GeoPoint point) => LatLng(point.lat, point.lon);

/// Postal subdivisions may have a shared side. Only stroke segments that
/// occur once, including edges of holes. The fill still uses the source rings.
class _PostalDrawing {
  final List<Polygon> fills = [];
  final List<Polyline> outlines = [];

  _PostalDrawing(PostcodeArea area) {
    final edges = <LatLng, Set<LatLng>>{};
    void toggle(LatLng a, LatLng b) {
      final others = edges.putIfAbsent(a, () => {});
      if (!others.add(b)) {
        others.remove(b);
        if (others.isEmpty) edges.remove(a);
      }
    }

    for (final part in area._polygons) {
      final rings = [
        for (final ring in part.rings) ring.map(_mapPoint).toList(),
      ];
      fills.add(
        Polygon(
          points: rings.first,
          holePointsList: rings.skip(1).toList(),
          color: const Color(0x2923B660),
        ),
      );
      for (final ring in rings) {
        for (var i = 1; i < ring.length; i++) {
          final a = ring[i - 1];
          final b = ring[i];
          if (a == b) continue;
          toggle(a, b);
          toggle(b, a);
        }
      }
    }
    // Draw whole paths rather than thousands of individual line widgets.
    while (edges.isNotEmpty) {
      final line = [edges.keys.first];
      while (edges.containsKey(line.last)) {
        final a = line.last;
        final b = edges[a]!.first;
        toggle(a, b);
        toggle(b, a);
        line.add(b);
        if (b == line.first) break;
      }
      outlines.add(
        Polyline(
          points: line,
          strokeWidth: 3,
          color: const Color(0xFF007641),
          borderColor: const Color(0xD9FFFFFF),
          borderStrokeWidth: 1.4,
        ),
      );
    }
  }
}

class _PostalMapPageState extends State<PostalMapPage>
    with WidgetsBindingObserver {
  final _controller = MapController();
  final _visible = PlaceKind.values.toSet();
  final _resetTiles = StreamController<void>.broadcast();
  late final _drawing = _PostalDrawing(widget.area);
  late final _tiles = TileLayer(
    urlTemplate:
        'https://wmts.geo.admin.ch/1.0.0/'
        'ch.swisstopo.pixelkarte-farbe/default/current/3857/{z}/{x}/{y}.jpeg',
    userAgentPackageName: 'ch.plzbingo.plzbingo',
    // Avoid a persistent cache of the areas viewed during a game.
    tileProvider:
        widget.tileProvider ??
        NetworkTileProvider(
          cachingProvider: const DisabledMapCachingProvider(),
        ),
    maxNativeZoom: 18,
    panBuffer: 0,
    keepBuffer: 1,
    reset: _resetTiles.stream,
    evictErrorTileStrategy: EvictErrorTileStrategy.notVisible,
    errorTileCallback: (_, error, trace) => _tileError(),
  );
  late final _fit = CameraFit.bounds(
    bounds: LatLngBounds(
      LatLng(widget.area.south, widget.area.west),
      LatLng(widget.area.north, widget.area.east),
    ),
    padding: const EdgeInsets.fromLTRB(24, 30, 24, 42),
    maxZoom: 17,
  );
  bool _warnedAboutTiles = false;
  Position? _position;
  StreamSubscription<Position>? _gps;
  Timer? _firstFixTimeout;
  bool _locating = false;
  int _gpsSession = 0;
  bool _loadingPlaces = true;
  bool _loadingTravel = true;
  List<Place> _places = const [];
  TravelInfo? _arrival;
  String? _placesMessage;

  static const _stopColor = Color(0xFF0755A7);
  static const _categories = {
    PlaceKind.hotel: ('Hotels', Icons.hotel_rounded, Color(0xFFBD2B37)),
    PlaceKind.restaurant: ('Restaurants', Icons.restaurant, Color(0xFFBA5100)),
    PlaceKind.bar: ('Bars', Icons.local_bar_rounded, Color(0xFF762EAF)),
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.selected != null) _places = [widget.selected!];
    unawaited(_loadPlaces());
    unawaited(_loadTravel());
  }

  Future<void> _loadPlaces() async {
    try {
      final data = await widget.places;
      if (!mounted) return;
      final all = <String, Place>{
        for (final place in [...data.hotels, ...data.restaurants, ...data.bars])
          place.id: place,
        if (widget.selected != null) widget.selected!.id: widget.selected!,
      };
      setState(() {
        _places = all.values.toList();
        _placesMessage = data.warning != null
            ? 'Betriebe nur teilweise geladen'
            : _places.isEmpty
            ? 'Keine Betriebe erfasst'
            : null;
        _loadingPlaces = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _placesMessage = 'Betriebe nicht verfügbar';
          _loadingPlaces = false;
        });
      }
    }
  }

  Future<void> _loadTravel() async {
    TravelInfo? result;
    try {
      result = await widget.travel;
    } catch (_) {
      // The map and all places remain usable without a connection.
    }
    if (mounted) {
      setState(() {
        _arrival = result;
        _loadingTravel = false;
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // On Android a permission dialog briefly makes the app inactive.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _stopLocation();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _gpsSession++;
    _firstFixTimeout?.cancel();
    unawaited(_gps?.cancel());
    unawaited(_resetTiles.close());
    _controller.dispose();
    super.dispose();
  }

  void _message(String message, {SnackBarAction? action}) {
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message), action: action));
  }

  void _tileError() {
    if (!mounted || _warnedAboutTiles) return;
    _warnedAboutTiles = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _message(
        'Die Hintergrundkarte ist unvollständig.',
        action: SnackBarAction(
          label: 'Neu laden',
          onPressed: () {
            if (!mounted) return;
            _warnedAboutTiles = false;
            _resetTiles.add(null);
          },
        ),
      );
    });
  }

  void _stopLocation() {
    _gpsSession++;
    _firstFixTimeout?.cancel();
    unawaited(_gps?.cancel());
    _gps = null;
    if (mounted && (_locating || _position != null)) {
      setState(() {
        _locating = false;
        _position = null;
      });
    }
  }

  Future<void> _toggleLocation() async {
    if (_locating || _gps != null) {
      _stopLocation();
      return;
    }
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    final session = ++_gpsSession;
    bool active() => mounted && session == _gpsSession;
    setState(() => _locating = true);
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!active()) return;
      if (!enabled) {
        _stopLocation();
        _message(
          'Ortung in den Einstellungen einschalten.',
          action: SnackBarAction(
            label: 'Öffnen',
            onPressed: Geolocator.openLocationSettings,
          ),
        );
        return;
      }
      var permission = await Geolocator.checkPermission();
      if (!active()) return;
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (!active()) return;
      if (permission != LocationPermission.whileInUse &&
          permission != LocationPermission.always) {
        _stopLocation();
        _message(
          'Kein Zugriff auf den Standort.',
          action: permission == LocationPermission.deniedForever
              ? SnackBarAction(
                  label: 'Freigabe',
                  onPressed: Geolocator.openAppSettings,
                )
              : null,
        );
        return;
      }
      // No background notification, no stored positions. Re-centre only on
      // the first fix, so the user can keep exploring the map afterwards.
      _firstFixTimeout = Timer(const Duration(seconds: 20), () {
        if (active() && _position == null) {
          _stopLocation();
          _message('Kein Standort empfangen. Bitte erneut versuchen.');
        }
      });
      _gps =
          Geolocator.getPositionStream(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.high,
              distanceFilter: 5,
            ),
          ).listen(
            (position) {
              if (!active()) return;
              final first = _position == null;
              setState(() {
                _position = position;
                _locating = false;
              });
              if (first) {
                _firstFixTimeout?.cancel();
                final point = LatLng(position.latitude, position.longitude);
                _controller.move(point, max(15.0, _controller.camera.zoom));
              }
            },
            onError: (Object error) {
              if (!active()) return;
              _stopLocation();
              _message('Standort derzeit nicht verfügbar.');
            },
            onDone: () {
              if (active()) _stopLocation();
            },
          );
    } catch (_) {
      if (!active()) return;
      _stopLocation();
      _message('Standort derzeit nicht verfügbar.');
    }
  }

  void _showArrival() {
    final arrival = _arrival;
    final point = arrival?.stop;
    if (arrival == null || point == null) {
      _message('Keine Ankunftshaltestelle auf der Karte verfügbar.');
      return;
    }
    _controller.move(_mapPoint(point), 16);
    _message(
      arrival.verified
          ? arrival.destination
          : '${arrival.destination} · Ziel-PLZ ungeprüft',
    );
  }

  Future<void> _openLink(String url) async {
    try {
      if (await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      )) {
        return;
      }
    } catch (_) {
      // A browser may be absent on the device.
    }
    if (mounted) _message('Link konnte nicht geöffnet werden.');
  }

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    final arrival = _arrival;
    final stop = arrival?.stop;
    final position = _position;
    final enabledPlaces = [
      for (final place in _places)
        if (place.kinds.any(_visible.contains)) place,
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'PLZ ${widget.area.plz}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        titleSpacing: 0,
        actions: [
          if (stop != null)
            IconButton(
              tooltip: 'Ankunftshaltestelle anzeigen',
              onPressed: _showArrival,
              icon: const Icon(Icons.train_rounded),
            ),
          IconButton(
            tooltip: 'Ganzes PLZ-Gebiet anzeigen',
            onPressed: () => _controller.fitCamera(_fit),
            icon: const Icon(Icons.crop_free_rounded),
          ),
          IconButton(
            tooltip: _locating || _gps != null
                ? 'Standortanzeige ausschalten'
                : 'Eigenen Standort anzeigen',
            onPressed: _toggleLocation,
            icon: _locating
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(
                    Icons.my_location_rounded,
                    color: position == null ? null : Colors.lightBlueAccent,
                  ),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  FlutterMap(
                    mapController: _controller,
                    options: MapOptions(
                      initialCameraFit: selected == null ? _fit : null,
                      initialCenter: selected == null
                          ? LatLng(
                              (widget.area.north + widget.area.south) / 2,
                              (widget.area.west + widget.area.east) / 2,
                            )
                          : _mapPoint(selected.point),
                      initialZoom: selected == null ? 12 : 17,
                      backgroundColor: const Color(0xFFE9E9E3),
                      minZoom: 7,
                      maxZoom: 20,
                      interactionOptions: const InteractionOptions(
                        flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                      ),
                    ),
                    children: [
                      _tiles,
                      PolygonLayer(
                        polygons: _drawing.fills,
                        simplificationTolerance: 0,
                      ),
                      PolylineLayer(
                        polylines: _drawing.outlines,
                        simplificationTolerance: 0,
                      ),
                      if (position != null)
                        IgnorePointer(
                          child: CircleLayer(
                            circles: [
                              CircleMarker(
                                point: LatLng(
                                  position.latitude,
                                  position.longitude,
                                ),
                                color: const Color(0x243FA8FF),
                                radius: position.accuracy,
                                useRadiusInMeter: true,
                                borderColor: const Color(0xB52175D0),
                                borderStrokeWidth: 1,
                              ),
                            ],
                          ),
                        ),
                      _PlacePins(
                        places: enabledPlaces,
                        visible: _visible,
                        selected: selected,
                        onPlace: widget.onPlace,
                      ),
                      if (arrival != null && stop != null)
                        MarkerLayer(
                          markers: [
                            Marker(
                              point: _mapPoint(stop),
                              width: 42,
                              height: 42,
                              alignment: Alignment.topCenter,
                              child: _MapPin(
                                label: arrival.destination,
                                color: _stopColor,
                                onTap: _showArrival,
                                child: const Icon(
                                  Icons.train_rounded,
                                  size: 20,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                      if (position != null)
                        IgnorePointer(
                          child: CircleLayer(
                            circles: [
                              CircleMarker(
                                point: LatLng(
                                  position.latitude,
                                  position.longitude,
                                ),
                                radius: 7,
                                color: const Color(0xFF0284F2),
                                borderColor: Colors.white,
                                borderStrokeWidth: 3,
                              ),
                            ],
                          ),
                        ),
                      const IgnorePointer(
                        child: Scalebar(alignment: Alignment.bottomLeft),
                      ),
                      _MapSources(openLink: _openLink),
                    ],
                  ),
                  if (_loadingPlaces || _loadingTravel)
                    const Align(
                      alignment: Alignment.topCenter,
                      child: LinearProgressIndicator(minHeight: 3),
                    ),
                ],
              ),
            ),
            if (position != null) _positionInfo(position),
            if (_placesMessage != null || (!_loadingTravel && stop == null))
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
                child: Text(
                  [
                    ?_placesMessage,
                    if (!_loadingTravel && stop == null)
                      'Kein ÖV-Ziel auf der Karte',
                  ].join(' · '),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(
                children: [
                  for (final category in _categories.entries)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: FilterChip(
                        label: Text(category.value.$1),
                        labelStyle: const TextStyle(color: Colors.white),
                        labelPadding: const EdgeInsets.symmetric(horizontal: 2),
                        avatar: Icon(
                          category.value.$2,
                          size: 17,
                          color: Colors.white,
                        ),
                        selected: _visible.contains(category.key),
                        selectedColor: category.value.$3,
                        showCheckmark: false,
                        onSelected: (on) => setState(() {
                          if (on) {
                            _visible.add(category.key);
                          } else {
                            _visible.remove(category.key);
                          }
                        }),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _positionInfo(Position position) {
    final inside = widget.area.contains(
      GeoPoint(position.latitude, position.longitude),
    );
    final accuracy = position.accuracy.round();
    return ListTile(
      dense: true,
      visualDensity: VisualDensity.compact,
      leading: const Icon(Icons.my_location, color: Colors.lightBlueAccent),
      title: Text(
        'Messpunkt ${inside ? 'innerhalb' : 'ausserhalb'} der PLZ · ±$accuracy m',
      ),
      onTap: () => _controller.move(
        LatLng(position.latitude, position.longitude),
        max(15.0, _controller.camera.zoom),
      ),
    );
  }
}

/// Bucket by world pixels, not screen pixels. A pan then leaves groups stable.
/// A multi-category business has one pin, whichever filters are currently on.
class _PlacePins extends StatelessWidget {
  final List<Place> places;
  final Set<PlaceKind> visible;
  final Place? selected;
  final void Function(BuildContext, Place) onPlace;

  const _PlacePins({
    required this.places,
    required this.visible,
    required this.selected,
    required this.onPlace,
  });

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    final buckets = <(int, int), List<Place>>{};
    for (final place in places) {
      final point = camera.projectAtZoom(
        _mapPoint(place.point),
        camera.zoom.floorToDouble(),
      );
      final cell = ((point.dx / 46).floor(), (point.dy / 46).floor());
      (buckets[cell] ??= []).add(place);
    }
    return MarkerLayer(
      markers: [
        for (final group in buckets.values) _marker(context, camera, group),
      ],
    );
  }

  Marker _marker(BuildContext context, MapCamera camera, List<Place> group) {
    final highlight = group.any((p) => p.id == selected?.id);
    final place = highlight ? selected! : group.first;
    final cluster = group.length > 1;
    final point = (cluster && !highlight)
        ? LatLngBounds.fromPoints(group.map((p) => _mapPoint(p.point)).toList())
              .center
        : _mapPoint(place.point);
    final kind = place.kinds.firstWhere(visible.contains);
    final category = _PostalMapPageState._categories[kind]!;
    final sameKind = group.every((p) => p.kinds.contains(kind));
    return Marker(
      point: point,
      width: 44,
      height: 44,
      child: _MapPin(
        label: cluster ? '${group.length} Betriebe' : place.name,
        color: sameKind ? category.$3 : const Color(0xFF343A43),
        highlight: highlight,
        onTap: () {
          if (!cluster) {
            onPlace(context, place);
          } else if (camera.zoom < 18 &&
              group.any(
                (p) =>
                    p.point.lat != place.point.lat ||
                    p.point.lon != place.point.lon,
              )) {
            MapController.of(context).move(point, min(camera.zoom + 2, 19.0));
          } else {
            _choosePlace(context, group);
          }
        },
        child: cluster
            ? FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '${group.length}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
              )
            : Icon(category.$2, color: Colors.white, size: 18),
      ),
    );
  }

  Future<void> _choosePlace(BuildContext context, List<Place> group) async {
    final sorted = group.toList()..sort((a, b) => a.name.compareTo(b.name));
    final place = await showModalBottomSheet<Place>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: ListView.builder(
          shrinkWrap: true,
          itemCount: sorted.length,
          itemBuilder: (context, i) {
            final place = sorted[i];
            final category = _PostalMapPageState
                ._categories[place.kinds.firstWhere(visible.contains)]!;
            return ListTile(
              leading: Icon(category.$2, color: category.$3),
              title: Text(place.name),
              subtitle: place.address == null ? null : Text(place.address!),
              onTap: () => Navigator.pop(sheet, place),
            );
          },
        ),
      ),
    );
    if (place != null && context.mounted) onPlace(context, place);
  }
}

class _MapPin extends StatelessWidget {
  final String label;
  final Color color;
  final Widget child;
  final VoidCallback onTap;
  final bool highlight;

  const _MapPin({
    required this.label,
    required this.color,
    required this.child,
    required this.onTap,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      button: true,
      excludeSemantics: true,
      onTap: onTap,
      child: Tooltip(
        message: label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Center(
            child: Container(
              width: highlight ? 40 : 31,
              height: highlight ? 40 : 31,
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color,
                border: Border.all(
                  color: highlight ? const Color(0xFFFFEB77) : Colors.white,
                  width: highlight ? 3.5 : 2,
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black38,
                    blurRadius: 4,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// Source credits remain legible next to the map without a second info panel.
class _MapSources extends StatelessWidget {
  final Future<void> Function(String) openLink;
  const _MapSources({required this.openLink});

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.bottomRight,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Material(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _credit(
                context,
                '©swisstopo',
                'https://www.swisstopo.admin.ch/de/quellenangabe-ogd-swisstopo',
              ),
              _credit(
                context,
                'POI: © OpenStreetMap',
                'https://www.openstreetmap.org/copyright?locale=de',
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _credit(BuildContext context, String label, String url) {
    return InkWell(
      onTap: () => openLink(url),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Text(label, style: Theme.of(context).textTheme.bodySmall),
      ),
    );
  }
}
