import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart' show ZipDecoder;
import 'package:crypto/crypto.dart' show sha256;
import 'package:csv/csv.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter/foundation.dart'
    show compute, LicenseEntryWithLineBreaks, LicenseRegistry;
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

part 'src/catalog.dart';
part 'src/geography.dart';
part 'src/assets.dart';
part 'src/services.dart';
part 'src/travel.dart';
part 'src/places.dart';
part 'src/map.dart';
part 'src/home.dart';
part 'src/details.dart';

const _appVersion = '1.0.0';
const _supportUrl = String.fromEnvironment(
  'PLZBINGO_SUPPORT_URL',
  defaultValue: 'https://github.com/rozu81/PLZBingo',
);
const _appUserAgent = 'PLZBingo/$_appVersion (Rozu Apps; $_supportUrl)';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'PLZBingo',
    ], await rootBundle.loadString('LICENSE'));
  });
  runApp(const PlzApp());
}

class PlzApp extends StatelessWidget {
  const PlzApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PLZBingo',
      debugShowCheckedModeBanner: false,
      locale: const Locale('de', 'CH'),
      supportedLocales: const [Locale('de', 'CH')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        brightness: Brightness.dark,
        colorSchemeSeed: Colors.red,
        useMaterial3: true,
      ),
      home: const PlzScreen(),
    );
  }
}
