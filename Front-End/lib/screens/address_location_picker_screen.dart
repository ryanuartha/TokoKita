import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme/app_colors.dart';
import '../theme/app_motion.dart';
import '../theme/app_radii.dart';
import '../widgets/app_back_button.dart';

class AddressLocationPickerScreen extends StatefulWidget {
  const AddressLocationPickerScreen({
    super.key,
    this.initialLocation,
    this.tileProvider,
  });

  final LatLng? initialLocation;
  final TileProvider? tileProvider;

  @override
  State<AddressLocationPickerScreen> createState() =>
      _AddressLocationPickerScreenState();
}

class _AddressLocationPickerScreenState
    extends State<AddressLocationPickerScreen> {
  late final MapController _mapController;
  late final StreamController<void> _tileLayerReset;
  late LatLng _mapCenter;
  LatLng? _selectedLocation;
  bool _isLocating = false;
  bool _hasLoadedMapTile = false;
  bool _hasTileLoadError = false;

  @override
  void initState() {
    super.initState();
    _mapController = MapController();
    _tileLayerReset = StreamController<void>.broadcast();
    _selectedLocation = widget.initialLocation;
    _mapCenter = widget.initialLocation ?? const LatLng(-2.5, 118.0);
  }

  @override
  void dispose() {
    _tileLayerReset.close();
    _mapController.dispose();
    super.dispose();
  }

  void _retryMapTiles() {
    setState(() {
      _hasLoadedMapTile = false;
      _hasTileLoadError = false;
    });
    _tileLayerReset.add(null);
  }

  Widget _buildMapTile(
    BuildContext context,
    Widget tileWidget,
    TileImage tile,
  ) {
    if (tile.loadFinishedAt != null && !tile.loadError && !_hasLoadedMapTile) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _hasLoadedMapTile) return;
        setState(() {
          _hasLoadedMapTile = true;
          _hasTileLoadError = false;
        });
      });
    }
    return tileWidget;
  }

  Future<void> _locateCurrentPosition() async {
    if (_isLocating) return;
    setState(() => _isLocating = true);
    String? errorMessage;
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        errorMessage = 'Aktifkan layanan lokasi perangkat, lalu coba lagi.';
      } else {
        var permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.denied) {
          permission = await Geolocator.requestPermission();
        }

        if (permission == LocationPermission.deniedForever) {
          errorMessage = 'Izin lokasi diblokir. Aktifkan izin lokasi TokoKita di Pengaturan.';
        } else if (permission == LocationPermission.denied) {
          errorMessage =
              'Izin lokasi diperlukan untuk menemukan posisi perangkat.';
        } else {
          final position = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.medium,
              timeLimit: Duration(seconds: 20),
            ),
          );
          final location = LatLng(position.latitude, position.longitude);
          if (!mounted) return;
          setState(() {
            _mapCenter = location;
            _selectedLocation = location;
          });
          _mapController.move(location, 16);
        }
      }
    } on TimeoutException {
      errorMessage = 'Sinyal lokasi belum didapat. Coba lagi di area terbuka atau pilih titik langsung di peta.';
    } on LocationServiceDisabledException {
      errorMessage =
          'Layanan lokasi perangkat nonaktif. Aktifkan lokasi, lalu coba lagi.';
    } on PermissionDeniedException {
      errorMessage = 'Izin lokasi belum diberikan. Aktifkan izin lokasi TokoKita di Pengaturan.';
    } on Exception catch (error, stackTrace) {
      debugPrint('Unable to get the current location: $error\n$stackTrace');
      errorMessage = 'Posisi perangkat belum dapat ditentukan. Anda tetap bisa memilih titik langsung di peta.';
    }

    if (!mounted) return;
    setState(() => _isLocating = false);
    if (errorMessage != null) {
      AppMotion.showSnackBar(context, SnackBar(content: Text(errorMessage)));
    }
  }

  Future<void> _openOpenStreetMapCopyright() async {
    final opened = await launchUrl(
      Uri.parse('https://carto.com/attributions'),
      mode: LaunchMode.externalApplication,
    );
    if (!opened && mounted) {
      AppMotion.showSnackBar(
        context,
        const SnackBar(
          content: Text('Halaman atribusi peta tidak dapat dibuka.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final initialZoom = widget.initialLocation == null ? 4.5 : 16.0;
    final selectedLocation = _selectedLocation;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.appBarSurface,
        elevation: 0,
        centerTitle: true,
        toolbarHeight: AppBackButton.toolbarHeight,
        leadingWidth: AppBackButton.leadingWidth,
        title: Text(
          'Pilih Titik Lokasi',
          style: TextStyle(
            color: AppColors.appBarForeground,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        leading: AppBackButton(
          onPressed: () => Navigator.pop(context),
          color: AppColors.appBarForeground,
        ),
      ),
      body: Column(
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  'Geser peta untuk memilih titik alamat. Lengkapi detail alamat jalan sebelum menyimpan.',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: Stack(
              children: [
                FlutterMap(
                  mapController: _mapController,
                  options: MapOptions(
                    initialCenter: _mapCenter,
                    initialZoom: initialZoom,
                    minZoom: 3,
                    maxZoom: 19,
                    onTap: (_, location) {
                      setState(() => _selectedLocation = location);
                    },
                  ),
                  children: [
                    TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      fallbackUrl: 'https://basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}.png',
                      userAgentPackageName: 'id.tokokita.app',
                      tileProvider: widget.tileProvider,
                      reset: _tileLayerReset.stream,
                      evictErrorTileStrategy: EvictErrorTileStrategy.notVisible,
                      tileBuilder: _buildMapTile,
                      errorTileCallback: (_, error, stackTrace) {
                        debugPrint(
                          'Unable to load address map tiles: $error\n$stackTrace',
                        );
                        if (mounted &&
                            !_hasLoadedMapTile &&
                            !_hasTileLoadError) {
                          setState(() => _hasTileLoadError = true);
                        }
                      },
                    ),
                    if (selectedLocation != null)
                      MarkerLayer(
                        markers: [
                          Marker(
                            point: selectedLocation,
                            width: 44,
                            height: 48,
                            child: Icon(
                              Icons.location_pin,
                              color: AppColors.primary,
                              size: 44,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
                Positioned(
                  right: 4,
                  bottom: 4,
                  child: Material(
                    color: AppColors.cardSurface.withValues(alpha: 0.9),
                    borderRadius: BorderRadius.circular(AppRadii.control),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(AppRadii.control),
                      onTap: _openOpenStreetMapCopyright,
                      child: const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 3,
                        ),
                        child: Text(
                          '© OpenStreetMap contributors · © CARTO',
                          style: TextStyle(fontSize: 10),
                        ),
                      ),
                    ),
                  ),
                ),
                if (!_hasLoadedMapTile)
                  Positioned(
                    top: 16,
                    left: 16,
                    right: 16,
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 360),
                        child: Material(
                          color: AppColors.cardSurface,
                          borderRadius: BorderRadius.circular(AppRadii.card),
                          elevation: 3,
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (_hasTileLoadError) ...[
                                  Text(
                                    'Peta belum dapat dimuat. Periksa koneksi internet lalu coba lagi.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: AppColors.textPrimary,
                                      fontSize: 12,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  TextButton.icon(
                                    onPressed: _retryMapTiles,
                                    icon: const Icon(Icons.refresh_rounded),
                                    label: const Text('Coba lagi'),
                                  ),
                                ] else ...[
                                  const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'Memuat peta...',
                                    style: TextStyle(
                                      color: AppColors.textPrimary,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  right: 16,
                  bottom: 56,
                  child: FloatingActionButton.small(
                    heroTag: 'address-location-current-position',
                    onPressed: _isLocating ? null : _locateCurrentPosition,
                    backgroundColor: AppColors.cardSurface,
                    foregroundColor: AppColors.primaryText,
                    child: _isLocating
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.my_location_rounded),
                  ),
                ),
              ],
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: AppColors.cardSurface,
              border: Border(top: BorderSide(color: AppColors.border)),
            ),
            child: SafeArea(
              top: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 960),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          selectedLocation == null
                              ? 'Ketuk peta untuk memilih lokasi.'
                              : 'Lokasi berhasil dipilih.',
                          key: const ValueKey('address-selected-coordinates'),
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          height: 48,
                          child: ElevatedButton(
                            key: const ValueKey('address-location-confirm'),
                            onPressed: selectedLocation == null
                                ? null
                                : () =>
                                      Navigator.pop(context, selectedLocation),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primaryActionSurface,
                              foregroundColor: AppColors.primaryForeground,
                              disabledBackgroundColor: AppColors.border,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                  AppRadii.control,
                                ),
                              ),
                            ),
                            child: const Text('Gunakan lokasi ini'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
