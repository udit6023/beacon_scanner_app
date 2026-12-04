# AIIMS Jammu Beacon Scanner

A Flutter app that loads the AIIMS Jammu indoor GeoJSON, renders the venue on
the `unified_map_view` MapLibre renderer, and uses `localization_engine`'s
continuous BLE scan stream to mark detected beacon points green.

## Run

This project uses the local package checkouts provided for this app. The
dependency paths in `pubspec.yaml` currently point to:

- `/Users/macmini/StudioProjects/unified_map_view`
- `/Users/macmini/StudioProjects/localization_engine`

From this directory:

```sh
flutter pub get
flutter run
```

Bluetooth permissions are requested by the localization engine when **Start
scanning** is tapped. The map loads without starting BLE. Choose a floor from
the chips above the map; beacons start red and stay green after their names are
observed by the scanner.

## Data flow

- Fetches the configured AIIMS Jammu `get-indoor-geojson-venue` endpoint.
- Walks nested response objects and lists to collect GeoJSON feature objects,
  including beacon features on each floor.
- Renders regular geometry and landmarks through `UnifiedMapController` and
  draws `type: beacons` point features with runtime colored markers.
- Starts `LocalizationEngine` in BLE-only mode on demand, observes
  `bluetoothScanResults`, and updates matching beacon markers.
- Stops and disposes the scanner when **Stop** is tapped or the app closes.

The endpoint API key is kept in `lib/main.dart` for this local demo. Move it to
runtime configuration before distributing the app.
