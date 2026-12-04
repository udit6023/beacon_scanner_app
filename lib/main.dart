import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:localization_engine/localization_engine.dart';
import 'package:unified_map_view/maplibre.dart';
import 'package:unified_map_view/unified_map_view.dart';

const _venueName = 'AIIMSJAMMU';
const _geoJsonUrl =
    'https://maps.iwayplus.in/secured/get-indoor-geojson-venue/'
    'AIIMSJAMMU?encryptionVersion=v2&api_key='
    '23a06030-e7c2-11f0-9e47-354845042064&expand=-1';

void main() => runApp(const BeaconScannerApp());

class BeaconScannerApp extends StatelessWidget {
  const BeaconScannerApp({super.key});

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
        home: const ScannerScreen(),
      );
}

class _Beacon {
  const _Beacon({
    required this.id,
    required this.name,
    required this.floor,
    required this.position,
    required this.feature,
  });

  final String id;
  final String name;
  final int? floor;
  final MapLocation position;
  final GeoJsonFeature feature;
}

class ScannerScreen extends StatefulWidget {
  const ScannerScreen({super.key});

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
  final Map<String, Uint8List> _beaconIcons = {};
  LocalizationEngine? _engine;
  StreamSubscription<Map<String, dynamic>?>? _scanSubscription;
  bool _loading = true;
  bool _mapStyleReady = false;
  bool _cameraCentered = false;
  bool _rendering = false;
  bool _scanning = false;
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
        mapLocation: MapLocation(latitude: 32.56361449037205, longitude: 75.03635674681276),
        zoom: 17,
        bearing: 0,
      ),
      showUserLocation: false,
    );
    // UnifiedMapController exposes the style callback through MapConfig.
    // Defer one frame after the provider rebuilds its layers before pushing
    // this app's manually fetched GeoJSON into the map.
    _mapController.updateConfig(_mapController.config.copyWith(
      onStyleLoadedCallback: (_) async {
        Future<void>.delayed(const Duration(milliseconds: 700), () {
          _mapStyleReady = true;
          unawaited(_renderSelectedFloor());
        });
      },
    ));
    unawaited(_loadVenue());
  }

  Future<void> _loadVenue() async {
    try {
      final beaconNamesFuture = _loadBeaconNames();
      final response = await http
          .get(Uri.parse(_geoJsonUrl))
          .timeout(const Duration(seconds: 45));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('GeoJSON request failed (${response.statusCode}).');
      }

      final decoded = jsonDecode(response.body);
      final beaconNames = await beaconNamesFuture;
      final featureMaps = _collectFeatureMaps(decoded);
      if (featureMaps.isEmpty) {
        throw const FormatException('The API response contained no GeoJSON features.');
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
          if (parsed.geometry.type == GeoJsonGeometryType.point && point == null) continue;
          final feature = GeoJsonFeature(
            buildingId: parsed.buildingId,
            id: parsed.id,
            // This map package expects Point coordinates nested one level deeper
            // than standard GeoJSON.
            geometry: point == null
                ? parsed.geometry
                : GeoJsonGeometry(type: GeoJsonGeometryType.point, coordinates: [point]),
            properties: {
              ...?parsed.properties,
              '_scannerFloor': floor,
            },
            associatedPolygons: parsed.associatedPolygons,
          );
          features.add(feature);
          if (_isBeacon(map) && feature.geometry.type == GeoJsonGeometryType.point) {
            final coordinates = point!;
            final properties = feature.properties ?? const <String, dynamic>{};
            final name = _beaconName(map, properties, beaconNames);
            if (name.isEmpty) continue;
            final id = '${feature.buildingId ?? ''}:${feature.id ?? name}:'
                '${floor ?? ''}:${coordinates[0]}:${coordinates[1]}';
            beacons.add(_Beacon(
              id: id,
              name: name,
              floor: floor,
              position: MapLocation(
                longitude: coordinates[0].toDouble(),
                latitude: coordinates[1].toDouble(),
              ),
              feature: feature,
            ));
          }
        } catch (_) {
          // Ignore non-GeoJSON metadata nodes; nested valid features are
          // collected independently by _collectFeatureMaps.
        }
      }

      if (features.isEmpty) throw const FormatException('No usable GeoJSON features found.');
      setState(() {
        _venue = GeoJsonFeatureCollection(features: features);
        _beacons = beacons;
        _floors = floorSet.toList()..sort();
        _selectedFloor = _floors.isEmpty ? null : (_floors.contains(0) ? 0 : _floors.first);
        _loading = false;
      });
      await _renderSelectedFloor();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString();
      });
    }
  }

  Future<Map<String, String>> _loadBeaconNames() async {
    try {
      final venueUri = Uri.parse(_geoJsonUrl);
      final uri = venueUri.replace(
        path: '/secured/venue/beacons',
        queryParameters: {'api_key': venueUri.queryParameters['api_key']!},
      );
      final response = await http.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'venueName': _venueName}),
      ).timeout(const Duration(seconds: 20));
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
    if (pair is! List || pair.length < 2 || pair[0] is! num || pair[1] is! num) {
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

  String _beaconName(Map<String, dynamic> raw, Map<String, dynamic> properties,
      Map<String, String> beaconNames) {
    final landmarkId = properties['landmarkId']?.toString() ?? raw['_id']?.toString();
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

  int? _featureFloor(Map<String, dynamic> raw) {
    final properties = raw['properties'];
    final value = raw['floor'] ?? raw['level'] ?? raw['floorNumber'] ??
        (properties is Map
            ? properties['floor'] ?? properties['level'] ?? properties['floorNumber']
            : null);
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '');
  }

  Future<void> _renderSelectedFloor() async {
    final venue = _venue;
    if (venue == null || !_mapController.controllerIsInitialized || !_mapStyleReady || _rendering) {
      return;
    }
    _rendering = true;
    try {
      final features = venue.features.where((feature) {
        final value = feature.properties?['_scannerFloor'];
        final floor = value is num ? value.toInt() : int.tryParse(value?.toString() ?? '');
        return floor == null || _selectedFloor == null || floor == _selectedFloor;
      }).toList();
      final beaconFeatureKeys = _beacons.map((b) => _featureKey(b.feature)).toSet();
      final mapFeatures = features
          .where((feature) => !beaconFeatureKeys.contains(_featureKey(feature)))
          .toList();

      await _mapController.clearAllGeoJsonFeatures();
      await _mapController.addGeoJsonFeatures(
        GeoJsonFeatureCollection(features: mapFeatures),
        deferMarkers: true,
      );
      final visibleBeacons = _beacons.where((b) =>
          b.floor == null || _selectedFloor == null || b.floor == _selectedFloor);
      final markers = <GeoJsonMarker>[];
      for (final beacon in visibleBeacons) {
        markers.add(GeoJsonMarker(
          id: _markerId(beacon),
          position: beacon.position,
          title: beacon.name,
          snippet: beacon.floor == null ? 'Beacon' : 'Beacon · Floor ${beacon.floor}',
          imageBytes: await _iconFor(_seenBeaconIds.contains(beacon.id)),
          imageSize: const Size(30, 30),
          textVisibility: true,
          customRendering: false,
          properties: {'type': 'beacons', 'name': beacon.name},
        ));
      }
      if (markers.isNotEmpty) await _mapController.addMarkers(markers);
      if (!_cameraCentered) {
        await _mapController.animateCamera(
          const MapLocation(latitude: 32.5644, longitude: 75.0352),
          zoom: 18,
        );
        _cameraCentered = true;
      }
    } catch (error) {
      if (mounted) setState(() => _error = 'Map rendering failed: $error');
    } finally {
      _rendering = false;
    }
  }

  String _featureKey(GeoJsonFeature feature) =>
      '${feature.buildingId ?? ''}:${feature.id ?? ''}';

  String _markerId(_Beacon beacon) =>
      'scan-beacon-${beacon.id.hashCode.toUnsigned(32)}';

  Future<Uint8List> _iconFor(bool seen) async {
    final color = seen ? const Color(0xff16a34a) : const Color(0xffdc2626);
    final key = color.toARGB32().toString();
    final cached = _beaconIcons[key];
    if (cached != null) return cached;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final center = const Offset(24, 24);
    canvas.drawCircle(center, 21, Paint()..color = color.withValues(alpha: .18));
    canvas.drawCircle(center, 15, Paint()..color = color);
    canvas.drawCircle(
      center,
      15,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
    final signalPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.8
      ..strokeCap = StrokeCap.round;
    for (final radius in [8.0, 13.0]) {
      final oval = Rect.fromCircle(center: center, radius: radius);
      canvas.drawArc(oval, -0.8, 1.6, false, signalPaint);
      canvas.drawArc(oval, 2.35, 1.6, false, signalPaint);
    }
    canvas.drawCircle(center, 2.5, Paint()..color = Colors.white);
    final image = await recorder.endRecording().toImage(48, 48);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    final icon = bytes!.buffer.asUint8List();
    _beaconIcons[key] = icon;
    return icon;
  }

  Future<void> _startScanning() async {
    if (_scanning || _loading) return;
    setState(() => _scanMessage = 'Requesting Bluetooth access…');
    try {
      final engine = LocalizationEngine(
        _venueName,
        localizationMode: LocalizationMode.onlyBle,
      );
      _engine = engine;
      _scanSubscription = engine.bluetoothScanResults.listen(
        (reading) {
          final name = reading?['name']?.toString().trim();
          if (name == null || name.isEmpty) return;
          final normalized = name.toLowerCase();
          final matches = _beacons.where((beacon) =>
              beacon.name.toLowerCase() == normalized ||
              beacon.name.toLowerCase().contains(normalized) ||
              normalized.contains(beacon.name.toLowerCase()));
          final newIds = matches.map((beacon) => beacon.id).where(_seenBeaconIds.add).toList();
          if (newIds.isEmpty || !mounted) return;
          setState(() => _scanMessage = 'Found ${matches.first.name}');
          unawaited(_updateBeaconMarkers(newIds));
        },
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
      if (mounted) setState(() => _scanMessage = 'Could not start scanning: $error');
    }
  }

  Future<void> _updateBeaconMarkers(List<String> ids) async {
    for (final id in ids) {
      final beacon = _beacons.firstWhere((item) => item.id == id);
      if (beacon.floor != null && _selectedFloor != null && beacon.floor != _selectedFloor) {
        continue;
      }
      final markerId = _markerId(beacon);
      await _mapController.removeMarker(markerId);
      await _mapController.addMarker(GeoJsonMarker(
        id: markerId,
        position: beacon.position,
        title: beacon.name,
        snippet: beacon.floor == null ? 'Beacon · detected' : 'Beacon · Floor ${beacon.floor}',
        imageBytes: await _iconFor(true),
        imageSize: const Size(30, 30),
        textVisibility: true,
        customRendering: false,
        properties: {'type': 'beacons', 'name': beacon.name, 'detected': true},
      ));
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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final visibleBeacons = _beacons.where((beacon) =>
        beacon.floor == null || _selectedFloor == null || beacon.floor == _selectedFloor).length;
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
                      const Text('Indoor Beacon Scanner',
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                      const SizedBox(height: 3),
                      Text(_loading ? 'Loading AIIMS Jammu map…' : 'AIIMS Jammu · $visibleBeacons beacons',
                          style: TextStyle(color: Colors.blueGrey.shade600, fontSize: 12)),
                    ],
                  ),
                ),
                if (_loading)
                  const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                else
                  Icon(Icons.location_on, color: Colors.blueGrey.shade400, size: 20),
              ],
            ),
          ),
        ),
      );

  Widget _floorPicker() => Container(
        margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), boxShadow: const [
          BoxShadow(color: Color(0x18000000), blurRadius: 12, offset: Offset(0, 4)),
        ]),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: _floors.map((floor) => Padding(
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
            )).toList(),
          ),
        ),
      );

  String _floorLabel(int floor) => floor == 0 ? 'Ground' : floor < 0 ? 'B${-floor}' : 'Floor $floor';

  Widget _errorCard() => Container(
        margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: const Color(0xfffef3f2), borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          const Icon(Icons.error_outline, color: Color(0xffb42318)),
          const SizedBox(width: 8),
          Expanded(child: Text(_error!, style: const TextStyle(color: Color(0xffb42318), fontSize: 12))),
          IconButton(onPressed: () { setState(() { _error = null; _loading = true; }); unawaited(_loadVenue()); }, icon: const Icon(Icons.refresh)),
        ]),
      );

  Widget _scanControls() => Container(
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), boxShadow: const [
          BoxShadow(color: Color(0x25000000), blurRadius: 18, offset: Offset(0, 7)),
        ]),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(children: [
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _scanning ? const Color(0xff16a34a) : Colors.blueGrey.shade300,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(child: Text(_scanMessage, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
              Text('${_seenBeaconIds.length} found', style: TextStyle(color: Colors.blueGrey.shade600, fontSize: 12)),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _scanning || _loading ? null : _startScanning,
                  icon: const Icon(Icons.radar),
                  label: const Text('Start scanning'),
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _scanning ? _stopScanning : null,
                  icon: const Icon(Icons.stop_circle_outlined),
                  label: const Text('Stop'),
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                ),
              ),
            ]),
          ],
        ),
      );
}
