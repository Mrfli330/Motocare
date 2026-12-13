
// ignore_for_file: public_member_api_docs

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:motocare/features/workshops/map_config.dart';

class CoordinatePickerScreen extends StatefulWidget {
  final double? initialLat;
  final double? initialLng;

  const CoordinatePickerScreen({
    super.key,
    this.initialLat,
    this.initialLng,
  });

  @override
  State<CoordinatePickerScreen> createState() =>
      _CoordinatePickerScreenState();
}

class _CoordinatePickerScreenState extends State<CoordinatePickerScreen> {
  final MapController _mapController = MapController();
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _coordinateController =
      TextEditingController();

  static const LatLng _balikpapanCenter = LatLng(-1.2379, 116.8529);

  double? _lat;
  double? _lng;

  bool _searching = false;
  bool _gettingLocation = false;
  bool _resolvingLink = false;
  bool _showCoordinateInput = false;

  String? _searchError;
  String? _coordinateError;

  List<_PlaceResult> _searchResults = [];

  @override
  void initState() {
    super.initState();

    _lat = widget.initialLat;
    _lng = widget.initialLng;

    if (_lat != null && _lng != null) {
      _coordinateController.text =
          '${_lat!.toStringAsFixed(7)}, ${_lng!.toStringAsFixed(7)}';
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _coordinateController.dispose();
    super.dispose();
  }

  void _setLocation(double lat, double lng, {double zoom = 17}) {
    if (!_isValidCoordinate(lat, lng)) {
      _showMessage('Koordinat tidak valid.');
      return;
    }

    setState(() {
      _lat = lat;
      _lng = lng;
      _searchResults = [];
      _searchError = null;
      _coordinateError = null;

      _coordinateController.text =
          '${lat.toStringAsFixed(7)}, ${lng.toStringAsFixed(7)}';
    });

    _mapController.move(LatLng(lat, lng), zoom);
  }

  bool _isValidCoordinate(double lat, double lng) {
    return lat.isFinite &&
        lng.isFinite &&
        lat >= -90 &&
        lat <= 90 &&
        lng >= -180 &&
        lng <= 180;
  }

  void _onTap(TapPosition position, LatLng latLng) {
    _setLocation(
      latLng.latitude,
      latLng.longitude,
      zoom: 17,
    );
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message)),
      );
  }

  // ============================================================
  // 1. PENCARIAN NAMA TEMPAT DAN ALAMAT
  // ============================================================

  Future<void> _searchPlace() async {
    final keyword = _searchController.text.trim();

    if (keyword.isEmpty) {
      setState(() {
        _searchError = 'Masukkan nama tempat atau alamat.';
        _searchResults = [];
      });
      return;
    }

    // Coba baca koordinat atau tautan Google Maps terlebih dahulu.
    final directCoordinate = _extractCoordinates(keyword);

    if (directCoordinate != null) {
      _setLocation(
        directCoordinate.$1,
        directCoordinate.$2,
      );
      FocusScope.of(context).unfocus();
      return;
    }

    // Tautan pendek Google Maps perlu dicoba diurai melalui redirect.
    if (_isGoogleMapsUrl(keyword)) {
      await _resolveGoogleMapsLink(keyword);
      return;
    }

    FocusScope.of(context).unfocus();

    setState(() {
      _searching = true;
      _searchError = null;
      _searchResults = [];
    });

    try {
      final query = '$keyword, Balikpapan, Indonesia';

      final uri = Uri.https(
        'nominatim.openstreetmap.org',
        '/search',
        {
          'q': query,
          'format': 'jsonv2',
          'limit': '8',
          'addressdetails': '1',
        },
      );

      final response = await http
          .get(
            uri,
            headers: {
              'User-Agent': 'MotoCare/1.0 (workshop location picker)',
              'Accept': 'application/json',
            },
          )
          .timeout(const Duration(seconds: 20));

      if (response.statusCode != 200) {
        throw Exception(
          'Layanan pencarian tidak merespons '
          '(${response.statusCode}).',
        );
      }

      final data = jsonDecode(response.body) as List<dynamic>;

      final results = data.map((item) {
        final json = item as Map<String, dynamic>;

        return _PlaceResult(
          name: json['name']?.toString().isNotEmpty == true
              ? json['name'].toString()
              : json['display_name'].toString(),
          address: json['display_name'].toString(),
          latitude: double.parse(json['lat'].toString()),
          longitude: double.parse(json['lon'].toString()),
        );
      }).toList();

      if (!mounted) return;

      setState(() {
        _searchResults = results;
        _searchError = results.isEmpty
            ? 'Lokasi tidak ditemukan. Coba nama jalan atau alamat lengkap.'
            : null;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _searchError = 'Pencarian gagal. Periksa koneksi internet.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _searching = false;
        });
      }
    }
  }

  void _selectPlace(_PlaceResult place) {
    _setLocation(
      place.latitude,
      place.longitude,
    );

    FocusScope.of(context).unfocus();
  }

  // ============================================================
  // 2. INPUT KOORDINAT MANUAL DAN GOOGLE MAPS
  // ============================================================

  bool _isGoogleMapsUrl(String value) {
    final lower = value.toLowerCase();

    return lower.contains('google.com/maps') ||
        lower.contains('maps.app.goo.gl') ||
        lower.contains('goo.gl/maps');
  }

  (double, double)? _extractCoordinates(String value) {
    final input = value.trim();

    // Format koordinat biasa: -1.2282495, 116.8712186
    final plainCoordinate = RegExp(
      r'^\s*(-?\d+(?:\.\d+)?)\s*[,;]\s*(-?\d+(?:\.\d+)?)\s*$',
    ).firstMatch(input);

    if (plainCoordinate != null) {
      final lat = double.tryParse(plainCoordinate.group(1)!);
      final lng = double.tryParse(plainCoordinate.group(2)!);

      if (lat != null && lng != null && _isValidCoordinate(lat, lng)) {
        return (lat, lng);
      }
    }

    // Format Google Maps: @latitude,longitude
    final atPattern = RegExp(
      r'@(-?\d+(?:\.\d+)?),\s*(-?\d+(?:\.\d+)?)',
    );

    final atMatch = atPattern.firstMatch(input);

    if (atMatch != null) {
      final lat = double.tryParse(atMatch.group(1)!);
      final lng = double.tryParse(atMatch.group(2)!);

      if (lat != null && lng != null && _isValidCoordinate(lat, lng)) {
        return (lat, lng);
      }
    }

    // Format Google Maps: !3dLATITUDE!4dLONGITUDE
    final dataPattern = RegExp(
      r'!3d(-?\d+(?:\.\d+)?)!4d(-?\d+(?:\.\d+)?)',
    );

    final dataMatch = dataPattern.firstMatch(input);

    if (dataMatch != null) {
      final lat = double.tryParse(dataMatch.group(1)!);
      final lng = double.tryParse(dataMatch.group(2)!);

      if (lat != null && lng != null && _isValidCoordinate(lat, lng)) {
        return (lat, lng);
      }
    }

    // Format query: ?q=latitude,longitude
    // atau &query=latitude,longitude
    final queryPattern = RegExp(
      r'(?:[?&](?:q|query|ll)=)(-?\d+(?:\.\d+)?)[,%20]+(-?\d+(?:\.\d+)?)',
      caseSensitive: false,
    );

    final queryMatch = queryPattern.firstMatch(input);

    if (queryMatch != null) {
      final lat = double.tryParse(queryMatch.group(1)!);
      final lng = double.tryParse(queryMatch.group(2)!);

      if (lat != null && lng != null && _isValidCoordinate(lat, lng)) {
        return (lat, lng);
      }
    }

    return null;
  }

  Future<void> _applyManualCoordinate() async {
    final value = _coordinateController.text.trim();

    if (value.isEmpty) {
      setState(() {
        _coordinateError = 'Masukkan koordinat atau tautan Google Maps.';
      });
      return;
    }

    final coordinate = _extractCoordinates(value);

    if (coordinate != null) {
      _setLocation(coordinate.$1, coordinate.$2);
      FocusScope.of(context).unfocus();
      return;
    }

    if (_isGoogleMapsUrl(value)) {
      await _resolveGoogleMapsLink(value);
      return;
    }

    setState(() {
      _coordinateError =
          'Format tidak dikenali. Contoh: -1.2282495, 116.8712186';
    });
  }

  Future<void> _resolveGoogleMapsLink(String value) async {
    final direct = _extractCoordinates(value);

    if (direct != null) {
      _setLocation(direct.$1, direct.$2);
      return;
    }

    final uri = Uri.tryParse(value);

    if (uri == null ||
        !uri.hasScheme ||
        !(uri.scheme == 'http' || uri.scheme == 'https')) {
      setState(() {
        _coordinateError = 'Tautan Google Maps tidak valid.';
        _searchError = 'Tautan Google Maps tidak valid.';
      });
      return;
    }

    FocusScope.of(context).unfocus();

    setState(() {
      _resolvingLink = true;
      _coordinateError = null;
      _searchError = null;
    });

    try {
      final response = await http
          .get(
            uri,
            headers: {
              'User-Agent': 'MotoCare/1.0 (workshop location picker)',
            },
          )
          .timeout(const Duration(seconds: 15));

      // Ambil URL akhir setelah pengalihan jika tersedia.
      final finalUrl = response.request?.url.toString() ?? uri.toString();

      final coordinate = _extractCoordinates(finalUrl);

      if (coordinate != null) {
        _setLocation(coordinate.$1, coordinate.$2);
        return;
      }

      // Beberapa tautan menyimpan koordinat pada HTML halaman.
      final htmlCoordinate = _extractCoordinates(response.body);

      if (htmlCoordinate != null) {
        _setLocation(htmlCoordinate.$1, htmlCoordinate.$2);
        return;
      }

      if (!mounted) return;

      setState(() {
        _coordinateError =
            'Koordinat tidak ditemukan dari tautan ini. '
            'Buka Google Maps, salin koordinat atau gunakan tautan panjang.';
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _coordinateError =
            'Tautan tidak dapat dibaca. Gunakan koordinat manual '
            'atau salin tautan Google Maps yang panjang.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _resolvingLink = false;
        });
      }
    }
  }

  // ============================================================
  // 3. LOKASI GPS OWNER
  // ============================================================

  Future<void> _getCurrentLocation() async {
    setState(() {
      _gettingLocation = true;
      _searchError = null;
    });

    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();

      if (!serviceEnabled) {
        _showMessage(
          'GPS belum aktif. Aktifkan lokasi pada pengaturan perangkat.',
        );
        return;
      }

      LocationPermission permission =
          await Geolocator.checkPermission();

      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied) {
        _showMessage('Izin lokasi ditolak.');
        return;
      }

      if (permission == LocationPermission.deniedForever) {
        _showMessage(
          'Izin lokasi ditolak permanen. Aktifkan melalui pengaturan aplikasi.',
        );
        await Geolocator.openAppSettings();
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      );

      if (!mounted) return;

      _setLocation(
        position.latitude,
        position.longitude,
        zoom: 18,
      );

      _showMessage('Lokasi GPS berhasil ditemukan.');
    } catch (e) {
      if (!mounted) return;

      _showMessage(
        'Tidak berhasil mengambil lokasi GPS. '
        'Periksa izin dan sinyal lokasi perangkat.',
      );
    } finally {
      if (mounted) {
        setState(() {
          _gettingLocation = false;
        });
      }
    }
  }

  // ============================================================
  // 4. TAMPILAN
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final center = (_lat != null && _lng != null)
        ? LatLng(_lat!, _lng!)
        : _balikpapanCenter;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Pilih Lokasi Bengkel'),
        actions: [
          IconButton(
            tooltip: 'Lokasi Saya',
            onPressed: _gettingLocation ? null : _getCurrentLocation,
            icon: _gettingLocation
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.my_location),
          ),
        ],
      ),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: center,
              initialZoom: MapConfig.defaultZoom,
              minZoom: 5,
              maxZoom: 19,
              onTap: _onTap,
            ),
            children: [
              TileLayer(
                urlTemplate: MapConfig.tileUrlTemplate,
                userAgentPackageName: 'com.motocare.app',
              ),
              if (_lat != null && _lng != null)
                MarkerLayer(
                  markers: [
                    Marker(
                      point: LatLng(_lat!, _lng!),
                      width: 48,
                      height: 48,
                      child: const Icon(
                        Icons.location_pin,
                        color: Colors.red,
                        size: 44,
                      ),
                    ),
                  ],
                ),
              SimpleAttributionLayer.singleLink(
                text: MapConfig.attributionText,
                showFlutterMapPrefix: true,
                onTap: () => launchUrl(
                  Uri.parse(MapConfig.attributionUrl),
                  mode: LaunchMode.externalApplication,
                ),
              ),
            ],
          ),

          // Panel pencarian dan input koordinat.
          Positioned(
            top: 12,
            left: 12,
            right: 12,
            child: Column(
              children: [
                Material(
                  elevation: 4,
                  borderRadius: BorderRadius.circular(12),
                  color: Theme.of(context).colorScheme.surface,
                  child: TextField(
                    controller: _searchController,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _searchPlace(),
                    decoration: InputDecoration(
                      hintText: 'Cari nama bengkel atau alamat...',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _searching
                          ? const Padding(
                              padding: EdgeInsets.all(14),
                              child: SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                            )
                          : IconButton(
                              tooltip: 'Cari lokasi',
                              onPressed: _searchPlace,
                              icon: const Icon(Icons.arrow_forward),
                            ),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(
                        vertical: 16,
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 8),

                Material(
                  elevation: 3,
                  borderRadius: BorderRadius.circular(10),
                  color: Theme.of(context).colorScheme.surface,
                  child: Column(
                    children: [
                      ListTile(
                        dense: true,
                        leading: const Icon(Icons.pin_drop_outlined),
                        title: const Text('Masukkan koordinat / Google Maps'),
                        trailing: Icon(
                          _showCoordinateInput
                              ? Icons.expand_less
                              : Icons.expand_more,
                        ),
                        onTap: () {
                          setState(() {
                            _showCoordinateInput = !_showCoordinateInput;
                          });
                        },
                      ),
                      if (_showCoordinateInput)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              TextField(
                                controller: _coordinateController,
                                minLines: 1,
                                maxLines: 3,
                                decoration: const InputDecoration(
                                  hintText:
                                      'Contoh: -1.2282495, 116.8712186\n'
                                      'Atau tempel tautan Google Maps...',
                                  border: OutlineInputBorder(),
                                  prefixIcon: Icon(Icons.location_on),
                                ),
                              ),
                              if (_coordinateError != null) ...[
                                const SizedBox(height: 6),
                                Text(
                                  _coordinateError!,
                                  style: TextStyle(
                                    color: Theme.of(context).colorScheme.error,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 8),
                              FilledButton.icon(
                                onPressed:
                                    _resolvingLink ? null : _applyManualCoordinate,
                                icon: _resolvingLink
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Icon(Icons.check),
                                label: Text(
                                  _resolvingLink
                                      ? 'Membaca tautan...'
                                      : 'Gunakan Koordinat',
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),

                if (_searchError != null)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(top: 8),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surface,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      _searchError!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),

                if (_searchResults.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(top: 8),
                    constraints: const BoxConstraints(maxHeight: 260),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surface,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: const [
                        BoxShadow(
                          color: Colors.black26,
                          blurRadius: 8,
                        ),
                      ],
                    ),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: _searchResults.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final place = _searchResults[index];

                        return ListTile(
                          leading: const Icon(Icons.location_on_outlined),
                          title: Text(
                            place.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            place.address,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onTap: () => _selectPlace(place),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),

          // Panel koordinat dan konfirmasi.
          Positioned(
            left: 12,
            right: 12,
            bottom: 12,
            child: Card(
              elevation: 4,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Lokasi yang dipilih',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _lat == null || _lng == null
                          ? 'Cari tempat, gunakan GPS, atau masukkan koordinat.'
                          : 'Latitude: ${_lat!.toStringAsFixed(7)}\n'
                              'Longitude: ${_lng!.toStringAsFixed(7)}',
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Jika perlu, kamu masih bisa mengetuk peta untuk '
                      'memperbaiki posisi pin.',
                      style: TextStyle(fontSize: 11),
                    ),
                    const SizedBox(height: 10),
                    FilledButton.icon(
                      onPressed: _lat == null || _lng == null
                          ? null
                          : () {
                              Navigator.pop(context, (_lat!, _lng!));
                            },
                      icon: const Icon(Icons.check_circle_outline),
                      label: const Text('Gunakan Lokasi Ini'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PlaceResult {
  final String name;
  final String address;
  final double latitude;
  final double longitude;

  const _PlaceResult({
    required this.name,
    required this.address,
    required this.latitude,
    required this.longitude,
  });
}
