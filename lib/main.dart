import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:localization_engine/localization_engine.dart';
import 'package:share_plus/share_plus.dart';
import 'package:unified_map_view/maplibre.dart';
import 'package:unified_map_view/unified_map_view.dart';

import 'beacon_battery.dart';
import 'beacon_export.dart';
import 'venue_catalog.dart';

const _beaconLabelPriority = 10000;
const _mapsApiKey = '23a06030-e7c2-11f0-9e47-354845042064';
const _devApiKey = '7cc62870-d67e-11f0-91ed-2f0eb903e7db';
const _mapsHost = 'maps.iwayplus.in';
const _devHost = 'dev.iwayplus.in';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Hive.initFlutter();
  final scannedBeacons = await Hive.openBox<String>(
    'scanned_beacons_aiims_jammu',
  );
  runApp(BeaconScannerApp(scannedBeacons: scannedBeacons));
}

class BeaconScannerApp extends StatelessWidget {
  const BeaconScannerApp({super.key, required this.scannedBeacons});

  final Box<String> scannedBeacons;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Indoor Beacon Scanner',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xff175cd3),
        brightness: Brightness.light,
      ),
      useMaterial3: true,
    ),
    home: VenueSelectionScreen(scannedBeacons: scannedBeacons),
  );
}

class VenueSelectionScreen extends StatefulWidget {
  const VenueSelectionScreen({super.key, required this.scannedBeacons});

  final Box<String> scannedBeacons;

  @override
  State<VenueSelectionScreen> createState() => _VenueSelectionScreenState();
}

class _VenueSelectionScreenState extends State<VenueSelectionScreen> {
  final TextEditingController _venueController = TextEditingController();
  final FocusNode _venueFocus = FocusNode();
  VenueOption? _selectedVenue;
  bool _useDev = false;
  String? _error;

  @override
  void dispose() {
    _venueController.dispose();
    _venueFocus.dispose();
    super.dispose();
  }

  void _openScanner() {
    final input = _venueController.text.trim();
    if (input.isEmpty) {
      setState(() => _error = 'Enter a venue name.');
      return;
    }
    final selected = _selectedVenue;
    final venueName = selected != null && selected.displayName == input
        ? selected.apiName
        : input;
    _venueFocus.unfocus();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ScannerScreen(
          scannedBeacons: widget.scannedBeacons,
          venueName: venueName,
          venueLabel: input,
          baseHost: _useDev ? _devHost : _mapsHost,
          apiKey: _useDev ? _devApiKey : _mapsApiKey,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final searching = _venueController.text.trim().isNotEmpty;
    final venues = searching
        ? venueSuggestions(_venueController.text, useDev: _useDev)
        : (_useDev ? devVenueOptions : mapsVenueOptions);
    return Scaffold(
      appBar: AppBar(title: const Text('Select venue')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Choose a server and venue',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 16),
                  SwitchListTile(
                    title: Text(_useDev ? _devHost : _mapsHost),
                    subtitle: const Text('Use dev server'),
                    value: _useDev,
                    onChanged: (useDev) => setState(() {
                      _useDev = useDev;
                      _selectedVenue = null;
                      _error = null;
                      _venueController.clear();
                    }),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _venueController,
                    focusNode: _venueFocus,
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      labelText: 'Venue name',
                      hintText: 'Search or enter another venue',
                      prefixIcon: const Icon(Icons.search),
                      border: const OutlineInputBorder(),
                      errorText: _error,
                    ),
                    onChanged: (_) => setState(() {
                      _selectedVenue = null;
                      _error = null;
                    }),
                    onSubmitted: (_) => _openScanner(),
                  ),
                  const SizedBox(height: 16),
                  Text(searching ? 'Suggestions' : 'Venues (${venues.length})'),
                  const SizedBox(height: 8),
                  Expanded(
                    child: venues.isEmpty
                        ? const Center(
                            child: Text(
                              'No matches. You can use the name you entered.',
                            ),
                          )
                        : ListView.builder(
                            itemCount: venues.length,
                            itemBuilder: (context, index) {
                              final option = venues[index];
                              return ListTile(
                                title: Text(option.displayName),
                                subtitle: option.apiName == option.displayName
                                    ? null
                                    : Text(option.apiName),
                                onTap: () {
                                  _venueController.text = option.displayName;
                                  _venueFocus.unfocus();
                                  setState(() {
                                    _selectedVenue = option;
                                    _error = null;
                                  });
                                },
                              );
                            },
                          ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _openScanner,
                    icon: const Icon(Icons.map_outlined),
                    label: const Text('Open venue map'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Beacon {
  const _Beacon({
    required this.id,
    required this.name,
    required this.building,
    required this.floor,
    required this.position,
    required this.feature,
  });

  final String id;
  final String name;
  final String building;
  final int? floor;
  final MapLocation position;
  final GeoJsonFeature feature;
}

class ScannerScreen extends StatefulWidget {
  const ScannerScreen({
    super.key,
    required this.scannedBeacons,
    required this.venueName,
    required this.venueLabel,
    required this.baseHost,
    required this.apiKey,
  });

  final Box<String> scannedBeacons;
  final String venueName;
  final String venueLabel;
  final String baseHost;
  final String apiKey;

  @override
  State<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends State<ScannerScreen> {
  late final UnifiedMapController _mapController;
  GeoJsonFeatureCollection? _venue;
  List<_Beacon> _beacons = const [];
  List<int> _floors = const [];
  int? _selectedFloor;
  final Set<String> _seenBeaconIds = {};
  final Map<String, int> _batteryByName = {};
  final Map<String, String> _unmarkedIwNames = {};
  final ValueNotifier<int> _statusRevision = ValueNotifier(0);
  final Map<String, Uint8List> _beaconIcons = {};
  LocalizationEngine? _engine;
  StreamSubscription<Map<String, dynamic>?>? _scanSubscription;
  bool _loading = true;
  bool _mapStyleReady = false;
  bool _cameraCentered = false;
  bool _rendering = false;
  bool _scanning = false;
  bool _focusedOnFirstScan = false;
  _Beacon? _pendingFocusBeacon;
  String? _error;
  String _scanMessage = 'Ready to scan';

  @override
  void initState() {
    super.initState();
    _mapController = UnifiedMapController(
      initialProvider: MapProvider.mapLibre,
      providers: {MapProvider.mapLibre: MaplibreMapProvider()},
      venueName: '',
      initialLocation: const UnifiedCameraPosition(
        mapLocation: MapLocation(
          latitude: 32.56361449037205,
          longitude: 75.03635674681276,
        ),
        zoom: 17,
        bearing: 0,
      ),
      showUserLocation: false,
      styleConfig: MapStyleConfig(immersive: false),
    );
    // UnifiedMapController exposes the style callback through MapConfig.
    // Defer one frame after the provider rebuilds its layers before pushing
    // this app's manually fetched GeoJSON into the map.
    _mapController.updateConfig(
      _mapController.config.copyWith(
        onStyleLoadedCallback: (_) async {
          Future<void>.delayed(const Duration(milliseconds: 700), () {
            _mapStyleReady = true;
            unawaited(_renderSelectedFloor());
          });
        },
      ),
    );
    unawaited(_loadVenue());
  }

  Uri _geoJsonUri(String venueName, String baseHost) => Uri.https(
    baseHost,
    '/secured/get-indoor-geojson-venue/$venueName',
    {'encryptionVersion': 'v2', 'api_key': widget.apiKey, 'expand': '-1'},
  );

  Future<void> _loadVenue() async {
    try {
      final venueName = widget.venueName;
      final venueUri = _geoJsonUri(venueName, widget.baseHost);
      final beaconNamesFuture = _loadBeaconNames(venueName, venueUri);
      final response = await http
          .get(venueUri)
          .timeout(const Duration(seconds: 45));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('GeoJSON request failed (${response.statusCode}).');
      }

      final decoded = jsonDecode(response.body);
      final beaconNames = await beaconNamesFuture;
      final featureMaps = _collectFeatureMaps(decoded);
      if (featureMaps.isEmpty) {
        throw const FormatException(
          'The API response contained no GeoJSON features.',
        );
      }

      final features = <GeoJsonFeature>[];
      final beacons = <_Beacon>[];
      final floorSet = <int>{};
      for (final map in featureMaps) {
        try {
          final floor = _featureFloor(map);
          if (floor != null) floorSet.add(floor);
          final parsed = GeoJsonFeature.fromJson(map);
          final point = parsed.geometry.type == GeoJsonGeometryType.point
              ? _pointCoordinates(parsed.geometry.coordinates)
              : null;
          if (parsed.geometry.type == GeoJsonGeometryType.point &&
              point == null) {
            continue;
          }
          final feature = GeoJsonFeature(
            buildingId: parsed.buildingId,
            id: parsed.id,
            // This map package expects Point coordinates nested one level deeper
            // than standard GeoJSON.
            geometry: point == null
                ? parsed.geometry
                : GeoJsonGeometry(
                    type: GeoJsonGeometryType.point,
                    coordinates: [point],
                  ),
            properties: {...?parsed.properties, '_scannerFloor': floor},
            associatedPolygons: parsed.associatedPolygons,
          );
          features.add(feature);
          if (_isBeacon(map) &&
              feature.geometry.type == GeoJsonGeometryType.point) {
            final coordinates = point!;
            final properties = feature.properties ?? const <String, dynamic>{};
            final name = _beaconName(map, properties, beaconNames);
            if (name.isEmpty) continue;
            final legacyId =
                '${feature.buildingId ?? ''}:${feature.id ?? name}:'
                '${floor ?? ''}:${coordinates[0]}:${coordinates[1]}';
            final id = venueName == 'AIIMSJAMMU'
                ? legacyId
                : '$venueName:$legacyId';
            beacons.add(
              _Beacon(
                id: id,
                name: name,
                building: _buildingName(map, feature),
                floor: floor,
                position: MapLocation(
                  longitude: coordinates[0].toDouble(),
                  latitude: coordinates[1].toDouble(),
                ),
                feature: feature,
              ),
            );
          }
        } catch (_) {
          // Ignore non-GeoJSON metadata nodes; nested valid features are
          // collected independently by _collectFeatureMaps.
        }
      }

      if (features.isEmpty) {
        throw const FormatException('No usable GeoJSON features found.');
      }
      if (!mounted) return;
      _seenBeaconIds.addAll(
        beacons
            .where((beacon) => widget.scannedBeacons.containsKey(beacon.id))
            .map((beacon) => beacon.id),
      );
      for (final beacon in beacons) {
        final saved = widget.scannedBeacons.get(beacon.id);
        if (saved == null) continue;
        try {
          final battery = (jsonDecode(saved) as Map)['batteryPercent'];
          if (battery is int) {
            _batteryByName[beacon.name.toLowerCase()] = battery;
          }
        } catch (_) {
          /* Older saved records may have a different shape. */
        }
      }
      final mappedNames = beacons.map((b) => b.name.toLowerCase()).toSet();
      _unmarkedIwNames.clear();
      for (final key in widget.scannedBeacons.keys) {
        if (key is! String) continue;
        final prefix = 'unmarked:$venueName:';
        final legacyPrefix = 'unmarked:';
        final name = key.startsWith(prefix)
            ? key.substring(prefix.length)
            : venueName == 'AIIMSJAMMU' &&
                  key.startsWith(legacyPrefix) &&
                  !key.substring(legacyPrefix.length).contains(':')
            ? key.substring(legacyPrefix.length)
            : null;
        if (name == null) continue;
        if (!mappedNames.contains(name)) {
          _unmarkedIwNames[name] = widget.scannedBeacons.get(key) ?? name;
        }
      }
      setState(() {
        _venue = GeoJsonFeatureCollection(features: features);
        _beacons = beacons;
        _floors = floorSet.toList()..sort();
        _selectedFloor = _floors.isEmpty
            ? null
            : (_floors.contains(0) ? 0 : _floors.first);
        _loading = false;
      });
      _statusRevision.value++;
      await _renderSelectedFloor();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString();
      });
    }
  }

  Future<Map<String, String>> _loadBeaconNames(
    String venueName,
    Uri venueUri,
  ) async {
    try {
      final uri = venueUri.replace(
        path: '/secured/venue/beacons',
        queryParameters: {'api_key': venueUri.queryParameters['api_key']!},
      );
      final response = await http
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'venueName': venueName}),
          )
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) return const {};
      final records = jsonDecode(response.body);
      if (records is! List) return const {};
      final names = <String, String>{};
      for (final record in records) {
        if (record is! Map) continue;
        final id = record['_id']?.toString();
        final name = record['name']?.toString().trim();
        if (id != null && name != null && name.isNotEmpty) names[id] = name;
      }
      return names;
    } catch (_) {
      return const {};
    }
  }

  List<num>? _pointCoordinates(dynamic coordinates) {
    if (coordinates is! List || coordinates.isEmpty) return null;
    final pair = coordinates.first is List ? coordinates.first : coordinates;
    if (pair is! List ||
        pair.length < 2 ||
        pair[0] is! num ||
        pair[1] is! num) {
      return null;
    }
    return [pair[0] as num, pair[1] as num];
  }

  /// Finds GeoJSON features recursively, so API data nested by building,
  /// floor, or collection is handled at every level.
  List<Map<String, dynamic>> _collectFeatureMaps(dynamic value) {
    final result = <Map<String, dynamic>>[];
    final seen = <String>{};

    void visit(dynamic node) {
      if (node is Map) {
        final map = Map<String, dynamic>.from(node);
        if (map['geometry'] is Map && map['properties'] is Map) {
          final key = jsonEncode(map);
          if (seen.add(key)) result.add(map);
          return;
        }
        for (final child in map.values) {
          if (child is Map || child is List) visit(child);
        }
      } else if (node is List) {
        for (final child in node) {
          if (child is Map || child is List) visit(child);
        }
      }
    }

    visit(value);
    return result;
  }

  bool _isBeacon(Map<String, dynamic> raw) {
    final properties = raw['properties'];
    final types = [
      raw['type'],
      raw['feature_type'],
      if (properties is Map) properties['type'],
      if (properties is Map) properties['feature_type'],
    ];
    return types.any((type) {
      final label = type?.toString().trim().toLowerCase();
      return label == 'beacon' || label == 'beacons';
    });
  }

  String _beaconName(
    Map<String, dynamic> raw,
    Map<String, dynamic> properties,
    Map<String, String> beaconNames,
  ) {
    final landmarkId =
        properties['landmarkId']?.toString() ?? raw['_id']?.toString();
    final knownName = beaconNames[landmarkId];
    if (knownName != null) return knownName;
    for (final value in [
      properties['name'],
      properties['beaconName'],
      properties['macId'],
      properties['node'],
      raw['name'],
      raw['id'],
    ]) {
      final text = value?.toString().trim() ?? '';
      if (text.isNotEmpty) return text;
    }
    return '';
  }

  String _buildingName(Map<String, dynamic> raw, GeoJsonFeature feature) {
    final properties = feature.properties ?? const <String, dynamic>{};
    for (final value in [
      properties['buildingName'],
      raw['buildingName'],
      properties['building_name'],
      raw['building_name'],
    ]) {
      final name = value?.toString().trim() ?? '';
      if (name.isNotEmpty) return name;
    }
    return feature.buildingId?.trim().isNotEmpty == true
        ? feature.buildingId!
        : 'Unknown building';
  }

  int? _featureFloor(Map<String, dynamic> raw) {
    final properties = raw['properties'];
    final value =
        raw['floor'] ??
        raw['level'] ??
        raw['floorNumber'] ??
        (properties is Map
            ? properties['floor'] ??
                  properties['level'] ??
                  properties['floorNumber']
            : null);
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '');
  }

  Future<void> _renderSelectedFloor() async {
    final venue = _venue;
    if (venue == null ||
        !_mapController.controllerIsInitialized ||
        !_mapStyleReady ||
        _rendering) {
      return;
    }
    final renderFloor = _selectedFloor;
    _rendering = true;
    try {
      final features = venue.features.where((feature) {
        final value = feature.properties?['_scannerFloor'];
        final floor = value is num
            ? value.toInt()
            : int.tryParse(value?.toString() ?? '');
        return floor == null || renderFloor == null || floor == renderFloor;
      }).toList();
      final beaconFeatureKeys = _beacons
          .map((b) => _featureKey(b.feature))
          .toSet();
      final mapFeatures = features
          .where((feature) => !beaconFeatureKeys.contains(_featureKey(feature)))
          .toList();

      await _mapController.clearAllGeoJsonFeatures();
      await _mapController.addGeoJsonFeatures(
        GeoJsonFeatureCollection(features: mapFeatures),
        deferMarkers: true,
      );
      final visibleBeacons = _beacons.where(
        (b) => b.floor == null || renderFloor == null || b.floor == renderFloor,
      );
      final markers = <GeoJsonMarker>[];
      for (final beacon in visibleBeacons) {
        markers.add(
          GeoJsonMarker(
            id: _markerId(beacon),
            position: beacon.position,
            title: beacon.name,
            snippet: beacon.floor == null
                ? 'Beacon'
                : 'Beacon · Floor ${beacon.floor}',
            imageBytes: await _iconFor(beacon),
            imageSize: const Size(150, 36),
            textVisibility: false,
            customRendering: false,
            priority: true,
            properties: {
              'type': 'beacons',
              'name': beacon.name,
              'priority': _beaconLabelPriority,
            },
          ),
        );
      }
      if (markers.isNotEmpty) await _mapController.addMarkers(markers);
      if (venue != _venue) return;
      final focus = _pendingFocusBeacon;
      if (focus != null &&
          (focus.floor == null || focus.floor == renderFloor)) {
        _pendingFocusBeacon = null;
        await _mapController.animateCamera(focus.position, zoom: 19);
        _cameraCentered = true;
      } else if (!_cameraCentered && focus == null) {
        final center = _venueCenter(venue);
        if (center != null) {
          await _mapController.animateCamera(center, zoom: 18);
          _cameraCentered = true;
        }
      }
    } catch (error) {
      if (mounted && venue == _venue) {
        setState(() => _error = 'Map rendering failed: $error');
      }
    } finally {
      _rendering = false;
      if (venue != _venue) _cameraCentered = false;
      if (mounted &&
          (venue != _venue ||
              _selectedFloor != renderFloor ||
              _pendingFocusBeacon != null)) {
        unawaited(_renderSelectedFloor());
      }
    }
  }

  MapLocation? _venueCenter(GeoJsonFeatureCollection venue) {
    if (_beacons.isNotEmpty) return _beacons.first.position;
    for (final feature in venue.features) {
      final coordinates = _firstCoordinate(feature.geometry.coordinates);
      if (coordinates != null) {
        return MapLocation(
          longitude: coordinates[0].toDouble(),
          latitude: coordinates[1].toDouble(),
        );
      }
    }
    return null;
  }

  List<num>? _firstCoordinate(dynamic value) {
    if (value is! List || value.isEmpty) return null;
    if (value.length >= 2 && value[0] is num && value[1] is num) {
      return [value[0] as num, value[1] as num];
    }
    for (final child in value) {
      final point = _firstCoordinate(child);
      if (point != null) return point;
    }
    return null;
  }

  String _featureKey(GeoJsonFeature feature) =>
      '${feature.buildingId ?? ''}:${feature.id ?? ''}';

  String _markerId(_Beacon beacon) =>
      'scan-beacon-${beacon.id.hashCode.toUnsigned(32)}';

  Future<Uint8List> _iconFor(_Beacon beacon) async {
    final seen = _seenBeaconIds.contains(beacon.id);
    final battery = _batteryByName[beacon.name.toLowerCase()];
    final color = seen
        ? (battery != null && battery < 30
              ? const Color(0xffea580c)
              : const Color(0xff16a34a))
        : const Color(0xffdc2626);
    final name = beacon.name;
    final key = '${color.toARGB32()}:$name';
    final cached = _beaconIcons[key];
    if (cached != null) return cached;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final badge = RRect.fromRectAndRadius(
      const Rect.fromLTWH(1, 1, 148, 34),
      const Radius.circular(17),
    );
    canvas.drawRRect(badge, Paint()..color = Colors.white);
    canvas.drawRRect(
      badge,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    const center = Offset(18, 18);
    canvas.drawCircle(center, 13, Paint()..color = color);
    final signalPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    for (final radius in [5.0, 9.0]) {
      final oval = Rect.fromCircle(center: center, radius: radius);
      canvas.drawArc(oval, -0.8, 1.6, false, signalPaint);
      canvas.drawArc(oval, 2.35, 1.6, false, signalPaint);
    }
    canvas.drawCircle(center, 1.8, Paint()..color = Colors.white);
    final label = TextPainter(
      text: TextSpan(
        text: name,
        style: const TextStyle(
          color: Color(0xff17202a),
          fontSize: 16,
          fontWeight: FontWeight.w700,
        ),
      ),
      maxLines: 1,
      ellipsis: '…',
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: 107);
    label.paint(canvas, Offset(36, (36 - label.height) / 2));
    final image = await recorder.endRecording().toImage(150, 36);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    final icon = bytes!.buffer.asUint8List();
    _beaconIcons[key] = icon;
    return icon;
  }

  Future<void> _startScanning() async {
    if (_scanning || _loading) return;
    _focusedOnFirstScan = false;
    setState(() => _scanMessage = 'Requesting Bluetooth access…');
    try {
      final engine = LocalizationEngine(
        widget.venueName,
        baseURL: 'https://${widget.baseHost}',
        localizationMode: LocalizationMode.onlyBle,
      );
      _engine = engine;
      _scanSubscription = engine.bluetoothScanResults.listen(
        _handleScanReading,
        onError: (Object error) {
          if (mounted) setState(() => _scanMessage = 'Scanner error: $error');
        },
      );
      if (mounted) {
        setState(() {
          _scanning = true;
          _scanMessage = 'Listening for nearby beacons';
        });
      }
    } catch (error) {
      await _stopScanning();
      if (mounted) {
        setState(() => _scanMessage = 'Could not start scanning: $error');
      }
    }
  }

  void _handleScanReading(Map<String, dynamic>? reading) {
    final name = reading?['name']?.toString().trim();
    if (name == null || name.isEmpty || !mounted) return;
    final normalized = name.toLowerCase();
    final battery = batteryPercentFromManufacturerHex(
      reading?['manufacturerHex'],
    );
    final matches = _beacons.where((beacon) {
      final candidate = beacon.name.toLowerCase();
      return candidate == normalized;
    }).toList();
    if (matches.isEmpty) {
      if (normalized.startsWith('iw') && _unmarkedIwNames[normalized] != name) {
        setState(() => _unmarkedIwNames[normalized] = name);
        _statusRevision.value++;
        unawaited(_saveUnmarkedName(normalized, name));
      }
      return;
    }

    final batteryChanged =
        battery != null && _batteryByName[normalized] != battery;
    if (batteryChanged) _batteryByName[normalized] = battery;

    final firstInThisScan = !_focusedOnFirstScan;
    if (firstInThisScan) {
      _focusedOnFirstScan = true;
      _focusFirstDetectedBeacon(matches.first);
    }
    final newlySeen = matches
        .where((beacon) => _seenBeaconIds.add(beacon.id))
        .toList();
    if (firstInThisScan || newlySeen.isNotEmpty || batteryChanged) {
      setState(() => _scanMessage = 'Found ${matches.first.name}');
      _statusRevision.value++;
    }
    if (newlySeen.isNotEmpty || batteryChanged) {
      unawaited(_saveDetectedBeacons(matches));
      unawaited(
        _updateBeaconMarkers(matches.map((beacon) => beacon.id).toList()),
      );
    }
  }

  Future<void> _saveUnmarkedName(String normalized, String name) async {
    try {
      await widget.scannedBeacons.put(
        'unmarked:${widget.venueName}:$normalized',
        name,
      );
    } catch (error) {
      if (mounted) {
        setState(() => _scanMessage = 'Could not save suggestion: $error');
      }
    }
  }

  void _focusFirstDetectedBeacon(_Beacon beacon) {
    _pendingFocusBeacon = beacon;
    if (beacon.floor != null && beacon.floor != _selectedFloor) {
      setState(() => _selectedFloor = beacon.floor);
      unawaited(_renderSelectedFloor());
    } else if (!_rendering &&
        _mapController.controllerIsInitialized &&
        _mapStyleReady) {
      _pendingFocusBeacon = null;
      _cameraCentered = true;
      unawaited(_mapController.animateCamera(beacon.position, zoom: 19));
    } else {
      unawaited(_renderSelectedFloor());
    }
  }

  Future<void> _saveDetectedBeacons(List<_Beacon> beacons) async {
    try {
      final detectedAt = DateTime.now().toUtc().toIso8601String();
      for (final beacon in beacons) {
        await widget.scannedBeacons.put(
          beacon.id,
          jsonEncode({
            'venue': widget.venueName,
            'id': beacon.id,
            'name': beacon.name,
            'building': beacon.building,
            'floor': beacon.floor,
            'batteryPercent': _batteryByName[beacon.name.toLowerCase()],
            'latitude': beacon.position.latitude,
            'longitude': beacon.position.longitude,
            'detectedAt': detectedAt,
          }),
        );
      }
    } catch (error) {
      if (mounted) {
        setState(() => _scanMessage = 'Could not save beacon: $error');
      }
    }
  }

  Future<void> _updateBeaconMarkers(List<String> ids) async {
    for (final id in ids) {
      final beacon = _beacons.firstWhere((item) => item.id == id);
      if (beacon.floor != null &&
          _selectedFloor != null &&
          beacon.floor != _selectedFloor) {
        continue;
      }
      final markerId = _markerId(beacon);
      await _mapController.removeMarker(markerId);
      await _mapController.addMarker(
        GeoJsonMarker(
          id: markerId,
          position: beacon.position,
          title: beacon.name,
          snippet: beacon.floor == null
              ? 'Beacon · detected'
              : 'Beacon · Floor ${beacon.floor}',
          imageBytes: await _iconFor(beacon),
          imageSize: const Size(150, 36),
          textVisibility: false,
          customRendering: false,
          priority: true,
          properties: {
            'type': 'beacons',
            'name': beacon.name,
            'detected': true,
            'priority': _beaconLabelPriority,
          },
        ),
      );
    }
    if (mounted) setState(() {});
  }

  Future<void> _stopScanning() async {
    await _scanSubscription?.cancel();
    _scanSubscription = null;
    final engine = _engine;
    _engine = null;
    if (engine != null) await engine.dispose();
    if (mounted) {
      setState(() {
        _scanning = false;
        _scanMessage = 'Scanning stopped · ${_seenBeaconIds.length} found';
      });
    }
  }

  @override
  void dispose() {
    unawaited(_scanSubscription?.cancel());
    final engine = _engine;
    if (engine != null) unawaited(engine.dispose());
    _mapController.dispose();
    _statusRevision.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final visibleBeacons = _beacons
        .where(
          (beacon) =>
              beacon.floor == null ||
              _selectedFloor == null ||
              beacon.floor == _selectedFloor,
        )
        .length;
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(child: UnifiedMapWidget(controller: _mapController)),
          SafeArea(
            child: Column(
              children: [
                _header(visibleBeacons),
                if (_floors.length > 1) _floorPicker(),
                if (_error != null) _errorCard(),
                const Spacer(),
                _scanControls(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _header(int visibleBeacons) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
    child: Material(
      elevation: 3,
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: const Color(0xffeaf1ff),
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(Icons.radar, color: Color(0xff175cd3)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Indoor Beacon Scanner',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    _loading
                        ? 'Loading ${widget.venueLabel} map…'
                        : '${widget.venueLabel} · $visibleBeacons beacons',
                    style: TextStyle(
                      color: Colors.blueGrey.shade600,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Change venue',
              onPressed: () async {
                if (_scanning) await _stopScanning();
                if (mounted) Navigator.of(context).pop();
              },
              icon: const Icon(Icons.swap_horiz),
            ),
            IconButton(
              tooltip: 'Beacon status',
              onPressed: _loading ? null : _openStatus,
              icon: const Icon(Icons.assessment_outlined),
            ),
            if (_loading)
              const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else
              Icon(
                Icons.location_on,
                color: Colors.blueGrey.shade400,
                size: 20,
              ),
          ],
        ),
      ),
    ),
  );

  Widget _floorPicker() => Container(
    margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      boxShadow: const [
        BoxShadow(
          color: Color(0x18000000),
          blurRadius: 12,
          offset: Offset(0, 4),
        ),
      ],
    ),
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: _floors
            .map(
              (floor) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: ChoiceChip(
                  label: Text(_floorLabel(floor)),
                  selected: floor == _selectedFloor,
                  onSelected: (_) {
                    setState(() => _selectedFloor = floor);
                    unawaited(_renderSelectedFloor());
                  },
                  visualDensity: VisualDensity.compact,
                ),
              ),
            )
            .toList(),
      ),
    ),
  );

  String _floorLabel(int floor) => floor == 0
      ? 'Ground'
      : floor < 0
      ? 'B${-floor}'
      : 'Floor $floor';

  void _openStatus() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _StatusPage(
          venueName: widget.venueName,
          savedBeacons: widget.scannedBeacons,
          beacons: _beacons,
          seenIds: _seenBeaconIds,
          batteries: _batteryByName,
          unmarkedNames: _unmarkedIwNames,
          revision: _statusRevision,
          onShowMap: (beacon) {
            Navigator.of(context).pop();
            _focusFirstDetectedBeacon(beacon);
          },
        ),
      ),
    );
  }

  Widget _errorCard() => Container(
    margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xfffef3f2),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      children: [
        const Icon(Icons.error_outline, color: Color(0xffb42318)),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            _error!,
            style: const TextStyle(color: Color(0xffb42318), fontSize: 12),
          ),
        ),
        IconButton(
          onPressed: () {
            setState(() {
              _error = null;
              _loading = true;
            });
            unawaited(_loadVenue());
          },
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
  );

  Widget _scanControls() => Container(
    margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
      boxShadow: const [
        BoxShadow(
          color: Color(0x25000000),
          blurRadius: 18,
          offset: Offset(0, 7),
        ),
      ],
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _scanning
                    ? const Color(0xff16a34a)
                    : Colors.blueGrey.shade300,
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                _scanMessage,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              '${_seenBeaconIds.length} found',
              style: TextStyle(color: Colors.blueGrey.shade600, fontSize: 12),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: _scanning || _loading ? null : _startScanning,
                icon: const Icon(Icons.radar),
                label: const Text('Start scanning'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _scanning ? _stopScanning : null,
                icon: const Icon(Icons.stop_circle_outlined),
                label: const Text('Stop'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: _loading ? null : _openStatus,
            icon: const Icon(Icons.assessment_outlined),
            label: const Text('View beacon status'),
          ),
        ),
      ],
    ),
  );
}

class _StatusPage extends StatefulWidget {
  const _StatusPage({
    required this.venueName,
    required this.savedBeacons,
    required this.beacons,
    required this.seenIds,
    required this.batteries,
    required this.unmarkedNames,
    required this.revision,
    required this.onShowMap,
  });

  final String venueName;
  final Box<String> savedBeacons;
  final List<_Beacon> beacons;
  final Set<String> seenIds;
  final Map<String, int> batteries;
  final Map<String, String> unmarkedNames;
  final ValueNotifier<int> revision;
  final ValueChanged<_Beacon> onShowMap;

  @override
  State<_StatusPage> createState() => _StatusPageState();
}

class _StatusPageState extends State<_StatusPage> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  String? _building;
  int? _floor;
  bool _showingFloor = false;
  bool _exporting = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _floorName(int? floor) => floor == null
      ? 'Unknown floor'
      : floor == 0
      ? 'Ground floor'
      : floor < 0
      ? 'Basement ${-floor}'
      : 'Floor $floor';

  String _counts(Iterable<_Beacon> beacons) {
    final list = beacons.toList();
    final found = list.where((b) => widget.seenIds.contains(b.id)).length;
    return '$found found / ${list.length} marked';
  }

  Future<void> _downloadExcel() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final records = <BeaconExportRecord>[];
      for (final beacon in widget.beacons) {
        String? detectedAt;
        final saved = widget.savedBeacons.get(beacon.id);
        if (saved != null) {
          try {
            final data = jsonDecode(saved);
            if (data is Map) detectedAt = data['detectedAt']?.toString();
          } catch (_) {
            // Legacy records may contain plain text.
          }
        }
        records.add(
          BeaconExportRecord(
            venue: widget.venueName,
            name: beacon.name,
            building: beacon.building,
            floor: beacon.floor,
            status: widget.seenIds.contains(beacon.id) ? 'Found' : 'Not found',
            batteryPercent: widget.batteries[beacon.name.toLowerCase()],
            latitude: beacon.position.latitude,
            longitude: beacon.position.longitude,
            detectedAt: detectedAt,
            id: beacon.id,
          ),
        );
      }
      for (final entry in widget.unmarkedNames.entries) {
        records.add(
          BeaconExportRecord(
            venue: widget.venueName,
            name: entry.value,
            building: '',
            floor: null,
            status: 'Found (unmarked)',
            batteryPercent: null,
            latitude: null,
            longitude: null,
            detectedAt: null,
            id: 'unmarked:${widget.venueName}:${entry.key}',
          ),
        );
      }
      records.sort((a, b) => a.name.compareTo(b.name));
      final bytes = buildBeaconWorkbook(records);
      final safeVenue = widget.venueName.replaceAll(
        RegExp(r'[^A-Za-z0-9_-]'),
        '_',
      );
      final filename = '${safeVenue}_beacons.xlsx';
      if (!mounted) return;
      final box = context.findRenderObject() as RenderBox?;
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              bytes,
              name: filename,
              mimeType:
                  'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
            ),
          ],
          fileNameOverrides: [filename],
          sharePositionOrigin: box == null
              ? null
              : box.localToGlobal(Offset.zero) & box.size,
          downloadFallbackEnabled: true,
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not export Excel file: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: widget.revision,
    builder: (context, _, child) {
      final groups = <String, List<_Beacon>>{};
      for (final beacon in widget.beacons) {
        groups.putIfAbsent(beacon.building, () => []).add(beacon);
      }
      final searching = _query.trim().isNotEmpty;
      final query = _query.trim().toLowerCase();
      final filtered =
          widget.beacons
              .where((beacon) => beacon.name.toLowerCase().contains(query))
              .toList()
            ..sort((a, b) => a.name.compareTo(b.name));
      final unmarked =
          widget.unmarkedNames.values
              .where((name) => !searching || name.toLowerCase().contains(query))
              .toList()
            ..sort((a, b) => a.compareTo(b));
      final title = _showingFloor
          ? _floorName(_floor)
          : _building ?? 'Beacon status';
      return Scaffold(
        appBar: AppBar(
          title: Text(title),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () {
              if (searching) {
                _searchController.clear();
                setState(() => _query = '');
                return;
              }
              if (_showingFloor) {
                setState(() => _showingFloor = false);
                return;
              }
              if (_building != null) {
                setState(() => _building = null);
                return;
              }
              Navigator.of(context).pop();
            },
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            OutlinedButton.icon(
              onPressed: _exporting ? null : _downloadExcel,
              icon: _exporting
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.download_outlined),
              label: const Text('Download all records as Excel'),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _searchController,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                labelText: 'Search beacon name',
                border: OutlineInputBorder(),
              ),
              onChanged: (value) => setState(() => _query = value),
            ),
            const SizedBox(height: 16),
            if (searching) ...[
              Text(
                'Mapped beacons (${filtered.length})',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              ...filtered.map(_beaconTile),
              const SizedBox(height: 16),
              Text(
                'Unmarked IW suggestions (${unmarked.length})',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              ...unmarked.map(
                (name) => ListTile(
                  leading: const Icon(Icons.add_location_alt_outlined),
                  title: Text(name),
                  subtitle: const Text('Found in scan · no mapped position'),
                ),
              ),
            ] else if (_building == null) ...[
              Text('Buildings', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 4),
              Text(_counts(widget.beacons)),
              const SizedBox(height: 12),
              ...((groups.keys.toList()..sort()).map(
                (building) => Card(
                  child: ListTile(
                    leading: const Icon(Icons.apartment),
                    title: Text(building),
                    subtitle: Text(_counts(groups[building]!)),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => setState(() => _building = building),
                  ),
                ),
              )),
              const SizedBox(height: 20),
              Text(
                'Unmarked IW suggestions (${unmarked.length})',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const Text(
                'Found during scanning but not marked in any building.',
              ),
              ...unmarked.map(
                (name) => ListTile(
                  leading: const Icon(Icons.add_location_alt_outlined),
                  title: Text(name),
                ),
              ),
            ] else if (!_showingFloor) ...[
              Text(
                _counts(groups[_building] ?? []),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              ..._floorTiles(groups[_building] ?? []),
            ] else ...[
              Text(
                _counts(
                  (groups[_building] ?? []).where((b) => b.floor == _floor),
                ),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              ...(groups[_building] ?? [])
                  .where((b) => b.floor == _floor)
                  .map(_beaconTile),
            ],
          ],
        ),
      );
    },
  );

  List<Widget> _floorTiles(List<_Beacon> beacons) {
    final floors = <int?, List<_Beacon>>{};
    for (final beacon in beacons) {
      floors.putIfAbsent(beacon.floor, () => []).add(beacon);
    }
    final keys = floors.keys.toList()
      ..sort((a, b) {
        if (a == null) return 1;
        if (b == null) return -1;
        return a.compareTo(b);
      });
    return keys
        .map(
          (floor) => Card(
            child: ListTile(
              leading: const Icon(Icons.layers_outlined),
              title: Text(_floorName(floor)),
              subtitle: Text(_counts(floors[floor]!)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => setState(() {
                _floor = floor;
                _showingFloor = true;
              }),
            ),
          ),
        )
        .toList();
  }

  Widget _beaconTile(_Beacon beacon) {
    final found = widget.seenIds.contains(beacon.id);
    final battery = widget.batteries[beacon.name.toLowerCase()];
    final color = found
        ? (battery != null && battery < 30
              ? const Color(0xffea580c)
              : const Color(0xff16a34a))
        : const Color(0xffdc2626);
    return Card(
      child: ListTile(
        leading: Icon(Icons.sensors, color: color),
        title: Text(
          beacon.name,
          style: TextStyle(color: color, fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          '${beacon.building} · ${_floorName(beacon.floor)}\n'
          '${found ? 'Found' : 'Not found'} · Battery ${battery == null ? 'unavailable' : '~$battery%'}',
        ),
        isThreeLine: true,
        trailing: IconButton(
          tooltip: 'Zoom to beacon on map',
          icon: const Icon(Icons.zoom_in_map),
          onPressed: () => widget.onShowMap(beacon),
        ),
        onTap: () => widget.onShowMap(beacon),
      ),
    );
  }
}
