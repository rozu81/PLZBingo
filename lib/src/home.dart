part of '../main.dart';

class PlzScreen extends StatefulWidget {
  final Future<PlzCatalog> Function()? loadCatalog;
  final Random? random;

  const PlzScreen({super.key, this.loadCatalog, this.random});

  @override
  State<PlzScreen> createState() => _PlzScreenState();
}

class _PlzScreenState extends State<PlzScreen> {
  static const _highlight = Color(0xFFAD2828); // red, like the Kivy version
  static const _accent = Color(0xFF4AB01E); // green "Next" button
  static const double _plzColumnWidth = 68;
  static const double _kantonColumnWidth = 68;
  static const double _headerActionSize = 48;

  late final _random = widget.random ?? Random();
  final _scroll = ScrollController();

  final Map<String, PlzEntry> _byPlz = {};
  List<String> _plzList = [];
  int _totalPlaces = 0;
  int _draws = 0;
  final List<HistoryEntry> _history = [];
  final _catalogStore = PlzCatalogStore(getApplicationSupportDirectory);
  PlzCatalog? _catalog;
  bool _updatingPlz = false;
  String? _updateStatus;

  final _services = LookupServices();
  // Startort for the public transport search (changeable by the user).
  String _start = 'Baden';

  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadData();
    _loadStart();
  }

  @override
  void dispose() {
    _services.close();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadStart() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString('start');
      if (saved != null && saved.isNotEmpty && mounted) {
        setState(() => _start = saved);
      }
    } catch (_) {
      // keep the default if storage is unavailable
    }
  }

  Future<void> _editStart() async {
    var draft = _start;
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Startort'),
        content: TextFormField(
          initialValue: _start,
          onChanged: (value) => draft = value,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'z. B. Baden, Zürich HB, Bern',
            helperText: 'ÖV-Haltestelle, keine Privatadresse',
          ),
          textInputAction: TextInputAction.done,
          onFieldSubmitted: (v) => Navigator.pop(dialogContext, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Abbrechen'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, draft),
            child: const Text('Übernehmen'),
          ),
        ],
      ),
    );
    final value = result?.trim();
    if (!mounted || value == null || value.isEmpty || value == _start) {
      return;
    }
    setState(() => _start = value);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('start', value);
    } catch (_) {
      // not saving is fine, the setting just won't survive an app restart
    }
  }

  Future<void> _showAppInfo() {
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Informationen'),
        scrollable: true,
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'PLZBingo · Version $_appVersion · Rozu Apps',
                style: Theme.of(dialogContext).textTheme.titleSmall,
              ),
              const SizedBox(height: 16),
              _sourceInfo(
                icon: Icons.map_outlined,
                title: 'PLZ, Gebietsgrenzen und Karte',
                description:
                    '©swisstopo · Amtliches Ortschaftenverzeichnis und Kartengrundlage '
                    'für die Schweiz und Liechtenstein.',
                linkLabel: 'swisstopo',
                url: 'https://www.swisstopo.admin.ch/de/amtliches-ortschaftenverzeichnis',
              ),
              const Divider(height: 24),
              _sourceInfo(
                icon: Icons.train,
                title: 'ÖV-Verbindungen',
                description:
                    'Fahrplanabfrage über transport.opendata.ch mit Daten von '
                    'opentransportdata.swiss.',
                linkLabel: 'transport.opendata.ch',
                url: 'https://transport.opendata.ch/',
              ),
              TextButton(
                onPressed: () =>
                    _openSource('https://opentransportdata.swiss/'),
                child: const Text('opentransportdata.swiss'),
              ),
              const Divider(height: 24),
              _sourceInfo(
                icon: Icons.pin_drop_outlined,
                title: 'Haltestellen',
                description: 'Bundesamt für Verkehr (BAV), Stand 27.12.2026. Die Fahrplansuche vergleicht eine Auswahl passender Haltestellen.',
                linkLabel: 'Haltestellen des öffentlichen Verkehrs',
                url: 'https://map.geo.admin.ch/?layers=ch.bav.haltestellen-oev',
              ),
              const Divider(height: 24),
              _sourceInfo(
                icon: Icons.restaurant_outlined,
                title: 'Hotels, Restaurants und Bars',
                description:
                    '© OpenStreetMap-Mitwirkende (ODbL). Abfrage über Overpass. '
                    'Die Einträge können unvollständig sein.',
                linkLabel: 'OpenStreetMap · Daten und Lizenz',
                url: 'https://www.openstreetmap.org/copyright?locale=de',
              ),
              const SizedBox(height: 12),
              Text(
                'Jede PLZ hat bei jeder Ziehung die gleiche Chance. Wiederholungen sind möglich. Der Spielverlauf wird nicht gespeichert.\n\n'
                'Für Fahrplan, Betriebe und Kartenhintergrund benötigt die App Internet. Bei der Verbindungssuche werden Start und Ziel abgefragt. Gib keine Privatadresse als Startort ein. Dein Standort wird nur auf Wunsch angezeigt; die Karte lädt den sichtbaren Ausschnitt online.',
                style: Theme.of(dialogContext).textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: () => _openSource(_supportUrl),
                icon: const Icon(Icons.open_in_new, size: 16),
                label: const Text('Projekt, Datenschutz und Kontakt'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              showLicensePage(
                context: context,
                applicationName: 'PLZBingo',
                applicationVersion: _appVersion,
              );
            },
            child: const Text('Open-Source-Lizenzen'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Schliessen'),
          ),
        ],
      ),
    );
  }

  Widget _sourceInfo({
    required IconData icon,
    required String title,
    required String description,
    required String linkLabel,
    required String url,
  }) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: theme.colorScheme.primary),
            const SizedBox(width: 8),
            Expanded(child: Text(title, style: theme.textTheme.titleSmall)),
          ],
        ),
        const SizedBox(height: 8),
        Text(description, style: theme.textTheme.bodyMedium),
        const SizedBox(height: 4),
        TextButton.icon(
          onPressed: () => _openSource(url),
          icon: const Icon(Icons.open_in_new, size: 16),
          label: Text(linkLabel),
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            alignment: Alignment.centerLeft,
          ),
        ),
      ],
    );
  }

  Future<void> _openSource(String address) async {
    try {
      if (await launchUrl(
        Uri.parse(address),
        mode: LaunchMode.externalApplication,
      )) {
        return;
      }
    } catch (_) {
      // Keep the address accessible if no browser can be opened.
    }
    if (!mounted) {
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Link öffnen'),
        content: SelectableText(
          'Der Browser konnte nicht geöffnet werden. '
          'Du kannst diese Adresse kopieren:\n\n$address',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Schliessen'),
          ),
        ],
      ),
    );
  }

  Future<PlzCatalog> _readCatalog() async {
    final saved = await _catalogStore.read();
    if (saved != null &&
        saved.published != null &&
        !saved.published!.isBefore(PlzCatalog.bundledDate)) {
      return saved;
    }
    return compute(
      PlzCatalog.fromBundledCsv,
      await rootBundle.loadString('assets/plzDE.csv'),
    );
  }

  Future<void> _loadData() async {
    try {
      final catalog = await (widget.loadCatalog ?? _readCatalog)();
      if (!mounted) {
        return;
      }
      setState(() => _applyCatalog(catalog));
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = 'Die Ortsliste konnte nicht geladen werden.\n$e';
        _loading = false;
      });
    }
  }

  void _applyCatalog(PlzCatalog catalog) {
    final grouped = PlzEntry.groupRows(catalog.rows);
    _byPlz
      ..clear()
      ..addAll(grouped);
    _plzList = grouped.keys.toList();
    _totalPlaces = grouped.values.fold(
      0,
      (sum, entry) => sum + entry.orte.length,
    );
    _services.useCatalog(catalog);
    _catalog = catalog;
    _error = null;
    _loading = false;
    // HistoryEntry contains its own immutable row: previous draws remain intact.
  }

  Future<void> _updatePlz() async {
    final current = _catalog;
    if (_updatingPlz || current == null) {
      return;
    }
    setState(() {
      _updatingPlz = true;
      _updateStatus = 'Prüfe den aktuellen PLZ-Datenstand …';
    });
    try {
      final result = await PlzCatalogUpdater(_catalogStore).check(
        current,
        onProgress: (message) {
          if (mounted) {
            setState(() => _updateStatus = message);
          }
        },
      );
      if (!mounted) {
        return;
      }
      setState(() => _applyCatalog(result.catalog));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.changed
                ? 'PLZ-Daten aktualisiert. ${_plzList.length} PLZ verfügbar.'
                : 'Die PLZ-Daten sind bereits aktuell.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) {
        return;
      }
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('PLZ-Aktualisierung fehlgeschlagen'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Die bisherige PLZ-Liste bleibt verfügbar.'),
                if (e is LookupFailure) ...[
                  const SizedBox(height: 8),
                  Text(e.message),
                ],
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text('Fehlerdetails'),
                  children: [SelectableText('$e')],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Schliessen'),
            ),
          ],
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _updatingPlz = false;
          _updateStatus = null;
        });
      }
    }
  }

  void _next() {
    if (_plzList.isEmpty) {
      return;
    }
    // choose a random PLZ uniformly from the unique PLZ
    final plz = _plzList[_random.nextInt(_plzList.length)];
    final row = _byPlz[plz]!;
    setState(() {
      _draws++;
      _history.add(HistoryEntry(row, _draws));
    });

    // Draws never trigger a remote lookup. Only opening a result starts one.
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _showDetails(PlzEntry row) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) =>
          PlaceSheet(entry: row, start: _start, services: _services),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_error != null) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(_error!, textAlign: TextAlign.center),
          ),
        ),
      );
    }

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          child: Column(
            children: [
              Expanded(
                child: CustomScrollView(
                  controller: _scroll,
                  slivers: [
                    SliverToBoxAdapter(child: _buildInfo()),
                    const SliverToBoxAdapter(child: SizedBox(height: 8)),
                    PinnedHeaderSliver(child: _buildHeader()),
                    SliverList.builder(
                      itemCount: _history.length,
                      itemBuilder: (context, index) =>
                          _row(_history[_history.length - 1 - index]),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              _buildNextButton(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInfo() {
    final theme = Theme.of(context);
    return Column(
      children: [
        Row(
          children: [
            const SizedBox(width: _headerActionSize),
            Expanded(
              child: Center(
                child: TextButton.icon(
                  onPressed: _editStart,
                  icon: const Icon(Icons.train, size: 18),
                  label: Text('Startort: $_start', textAlign: TextAlign.center),
                ),
              ),
            ),
            SizedBox(
              width: _headerActionSize,
              height: _headerActionSize,
              child: IconButton(
                tooltip: 'Informationen und Datenquellen',
                onPressed: _showAppInfo,
                color: theme.colorScheme.primary,
                icon: const Icon(Icons.info_outline),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(color: theme.dividerColor),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              // Equal side slots keep both text lines centred in the box.
              const SizedBox(width: _headerActionSize),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: 16,
                        runSpacing: 4,
                        alignment: WrapAlignment.center,
                        children: [
                          Text(
                            'PLZ: ${_plzList.length}',
                            style: theme.textTheme.bodySmall,
                          ),
                          Text(
                            'Orte: $_totalPlaces',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _updateStatus ?? _catalog?.label ?? '',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
              SizedBox(
                width: _headerActionSize,
                height: _headerActionSize,
                child: IconButton(
                  tooltip: 'PLZ-Daten aktualisieren',
                  onPressed: _updatingPlz ? null : _updatePlz,
                  color: theme.colorScheme.primary,
                  icon: _updatingPlz
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh, size: 20),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'Ziehungen: $_draws',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _cell(
    String text, {
    bool bold = false,
    double? width,
    TextAlign align = TextAlign.left,
  }) {
    final label = Text(
      text,
      textAlign: align,
      maxLines: bold ? 1 : null,
      softWrap: !bold,
      style: TextStyle(
        fontSize: bold ? 13 : 15,
        fontWeight: bold ? FontWeight.bold : FontWeight.normal,
      ),
    );
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
      child: bold
          ? FittedBox(
              fit: BoxFit.scaleDown,
              alignment: align == TextAlign.center
                  ? Alignment.center
                  : Alignment.centerLeft,
              child: label,
            )
          : label,
    );
    if (width != null) {
      return SizedBox(width: width, child: content);
    }
    return Expanded(child: content);
  }

  Widget _buildHeader() {
    return Container(
      color: const Color(0xFF383638),
      child: Row(
        children: [
          _cell('PLZ', bold: true, width: _plzColumnWidth),
          _cell('Ort', bold: true),
          _cell(
            'Kanton',
            bold: true,
            width: _kantonColumnWidth,
            align: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _row(HistoryEntry entry) {
    final isCurrent = entry.draw == _draws;
    return Material(
      key: ValueKey(entry.draw),
      color: isCurrent ? _highlight : Colors.transparent,
      child: InkWell(
        onTap: () => _showDetails(entry.row),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              _cell(entry.row.plz, width: _plzColumnWidth),
              _cell(entry.row.summary),
              _cell(
                entry.row.kanton,
                width: _kantonColumnWidth,
                align: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNextButton() {
    return SizedBox(
      width: double.infinity,
      height: MediaQuery.sizeOf(context).height < 460 ? 56 : 72,
      child: OutlinedButton(
        onPressed: _next,
        style: OutlinedButton.styleFrom(
          foregroundColor: _accent,
          side: const BorderSide(color: _accent, width: 2),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(36),
          ),
        ),
        child: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text('Nächste PLZ', style: TextStyle(fontSize: 32)),
        ),
      ),
    );
  }
}
