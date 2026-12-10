import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tokokita/screens/address_location_picker_screen.dart';

void main() {
  testWidgets('Location button explains when device location is disabled', (
    tester,
  ) async {
    final previousPlatform = GeolocatorPlatform.instance;
    GeolocatorPlatform.instance = _FakeGeolocatorPlatform(
      locationServiceEnabled: false,
    );
    addTearDown(() => GeolocatorPlatform.instance = previousPlatform);

    await tester.pumpWidget(
      MaterialApp(
        home: AddressLocationPickerScreen(tileProvider: _TestTileProvider()),
      ),
    );
    await tester.tap(find.byIcon(Icons.my_location_rounded));
    await tester.pump();

    expect(
      find.text('Aktifkan layanan lokasi perangkat, lalu coba lagi.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Location timeout suggests practical next steps', (tester) async {
    final previousPlatform = GeolocatorPlatform.instance;
    GeolocatorPlatform.instance = _FakeGeolocatorPlatform(
      locationServiceEnabled: true,
      positionError: TimeoutException('No location fix'),
    );
    addTearDown(() => GeolocatorPlatform.instance = previousPlatform);

    await tester.pumpWidget(
      MaterialApp(
        home: AddressLocationPickerScreen(tileProvider: _TestTileProvider()),
      ),
    );
    await tester.tap(find.byIcon(Icons.my_location_rounded));
    await tester.pump();

    expect(
      find.text(
        'Sinyal lokasi belum didapat. Coba lagi di area terbuka atau pilih titik langsung di peta.',
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Permanently denied location permission is explained', (
    tester,
  ) async {
    final previousPlatform = GeolocatorPlatform.instance;
    GeolocatorPlatform.instance = _FakeGeolocatorPlatform(
      locationServiceEnabled: true,
      permission: LocationPermission.deniedForever,
    );
    addTearDown(() => GeolocatorPlatform.instance = previousPlatform);

    await tester.pumpWidget(
      MaterialApp(
        home: AddressLocationPickerScreen(tileProvider: _TestTileProvider()),
      ),
    );
    await tester.tap(find.byIcon(Icons.my_location_rounded));
    await tester.pump();

    expect(
      find.text(
        'Izin lokasi diblokir. Aktifkan izin lokasi TokoKita di Pengaturan.',
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Street map lets the customer select and return a map pin', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    LatLng? selectedLocation;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  selectedLocation = await Navigator.push<LatLng>(
                    context,
                    MaterialPageRoute<LatLng>(
                      builder: (context) => AddressLocationPickerScreen(
                        tileProvider: _TestTileProvider(),
                      ),
                    ),
                  );
                },
                child: const Text('Buka peta'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Buka peta'));
    await tester.pumpAndSettle();

    expect(find.text('Memuat peta...'), findsNothing);
    final tileLayer = tester.widget<TileLayer>(find.byType(TileLayer));
    expect(
      tileLayer.fallbackUrl,
      'https://basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}.png',
    );
    expect(
      tileLayer.tileProvider.headers['User-Agent'],
      'flutter_map (id.tokokita.app)',
    );
    expect(tileLayer.errorTileCallback, isNotNull);
    expect(tileLayer.tileBuilder, isNotNull);
    expect(find.text('© OpenStreetMap contributors · © CARTO'), findsOneWidget);

    final mapRect = tester.getRect(find.byType(FlutterMap));
    await tester.tapAt(
      mapRect.topLeft + Offset(mapRect.width * 0.35, mapRect.height * 0.4),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();

    expect(find.text('Lokasi berhasil dipilih.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('address-location-confirm')));
    await tester.pumpAndSettle();

    expect(selectedLocation, isNotNull);
    expect(selectedLocation!.latitude, inInclusiveRange(-90, 90));
    expect(selectedLocation!.longitude, inInclusiveRange(-180, 180));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Map stays full bleed while picker controls adapt to size', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;

    tester.view.physicalSize = const Size(1280, 900);
    await tester.pumpWidget(
      MaterialApp(
        home: AddressLocationPickerScreen(tileProvider: _TestTileProvider()),
      ),
    );
    await tester.pumpAndSettle();
    final mapRect = tester.getRect(find.byType(FlutterMap));
    final confirmRect = tester.getRect(
      find.byKey(const ValueKey('address-location-confirm')),
    );
    expect(mapRect.left, 0);
    expect(mapRect.width, 1280);
    expect(confirmRect.width, lessThanOrEqualTo(960));
    expect(confirmRect.center.dx, 640);
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(640, 360);
    await tester.pumpWidget(
      MaterialApp(
        home: AddressLocationPickerScreen(tileProvider: _TestTileProvider()),
      ),
    );
    await tester.pumpAndSettle();
    final shortConfirmRect = tester.getRect(
      find.byKey(const ValueKey('address-location-confirm')),
    );
    expect(shortConfirmRect.bottom, lessThanOrEqualTo(360));
    expect(tester.takeException(), isNull);
  });
}

class _FakeGeolocatorPlatform extends GeolocatorPlatform {
  _FakeGeolocatorPlatform({
    required this.locationServiceEnabled,
    this.permission = LocationPermission.whileInUse,
    this.positionError,
  });

  final bool locationServiceEnabled;
  final LocationPermission permission;
  final Object? positionError;

  @override
  Future<bool> isLocationServiceEnabled() async => locationServiceEnabled;

  @override
  Future<LocationPermission> checkPermission() async => permission;

  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async {
    if (positionError != null) throw positionError!;
    return Position(
      latitude: -6.2,
      longitude: 106.8,
      timestamp: DateTime(2026),
      accuracy: 10,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );
  }
}

class _TestTileProvider extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      MemoryImage(TileProvider.transparentImage);
}
