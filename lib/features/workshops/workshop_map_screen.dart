
// ignore_for_file: public_member_api_docs

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:motocare/data/models/user_model.dart';
import 'package:motocare/data/models/workshop_model.dart';
import 'package:motocare/data/repositories/conversation_repository.dart';
import 'package:motocare/features/chat/chat_screen.dart';
import 'package:motocare/features/user/booking/booking_form_screen.dart';
import 'package:motocare/features/user/booking/booking_list_user_screen.dart';
import 'package:motocare/features/workshops/location_service.dart';
import 'package:motocare/features/workshops/map_config.dart';
import 'package:motocare/features/workshops/routing_service.dart';
import 'package:motocare/features/workshops/workshop_map_service.dart';
import 'package:motocare/services/mode_service.dart';
import 'package:motocare/services/supabase_service.dart';

/// Halaman pencarian bengkel dari Supabase dengan peta OpenStreetMap.
class WorkshopMapScreen extends StatefulWidget {
  final UserModel user;

  const WorkshopMapScreen({super.key, required this.user});

  @override
  State<WorkshopMapScreen> createState() => _WorkshopMapScreenState();
}

class _WorkshopMapScreenState extends State<WorkshopMapScreen> {
  final MapController _mapController = MapController();
  final WorkshopMapService _service = WorkshopMapService(null);
  final LocationService _locationService = LocationService.instance;
  final TextEditingController _searchController = TextEditingController();

  Timer? _searchDebounce;

  List<WorkshopModel> _workshops = const [];
  UserLocation? _userLocation;

  bool _loading = true;
  bool _locationLoading = false;

  String? _error;
  String? _locationError;

  String _keyword = '';
  double? _maxDistanceKm;
  WorkshopModel? _selected;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    // Tampilkan data terlebih dahulu sambil meminta lokasi pengguna.
    await Future.wait([
      _fetchWorkshops(),
      _resolveLocation(refreshResults: false),
    ]);

    // Muat ulang agar jarak dan filter menggunakan koordinat GPS terbaru.
    if (mounted && _userLocation != null) {
      await _fetchWorkshops();
    }
  }

  Future<void> _fetchWorkshops() async {
    if (!mounted) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final result = await _service.searchWorkshops(
        WorkshopSearchFilter(
          keyword: _keyword,
          onlyActive: true,
          refLat: _userLocation?.latitude,
          refLng: _userLocation?.longitude,
          maxDistanceMeters: _maxDistanceKm != null
              ? _maxDistanceKm! * 1000.0
              : null,
        ),
      );

      if (!mounted) return;

      var workshops = List<WorkshopModel>.from(result.workshops);

      // Urutkan berdasarkan jarak jika lokasi pengguna tersedia.
      if (_userLocation != null) {
        workshops.sort((a, b) {
          final distanceA = a.distanceTo(
                _userLocation!.latitude,
                _userLocation!.longitude,
              ) ??
              double.infinity;

          final distanceB = b.distanceTo(
                _userLocation!.latitude,
                _userLocation!.longitude,
              ) ??
              double.infinity;

          return distanceA.compareTo(distanceB);
        });
      }

      setState(() {
        _workshops = workshops;
        _loading = false;

        if (_selected != null &&
            !workshops.any((w) => w.id == _selected!.id)) {
          _selected = null;
        }
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _error = 'Gagal memuat bengkel: $e';
        _loading = false;
        _workshops = const [];
        _selected = null;
      });
    }
  }

  Future<void> _resolveLocation({
    bool refreshResults = true,
  }) async {
    if (_locationLoading) return;

    setState(() {
      _locationLoading = true;
      _locationError = null;
    });

    try {
      final result = await _locationService.resolveLocation();

      if (!mounted) return;

      if (result.isSuccess && result.location != null) {
        setState(() {
          _userLocation = result.location;
          _locationError = null;
        });

        try {
          _mapController.move(
            LatLng(
              result.location!.latitude,
              result.location!.longitude,
            ),
            MapConfig.defaultZoom,
          );
        } catch (_) {
          // Peta mungkin belum selesai dibuat.
        }

        if (refreshResults) {
          await _fetchWorkshops();
        }
      } else {
        setState(() {
          _locationError = result.message;
        });
      }
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _locationError = 'Gagal mendapatkan lokasi: $e';
      });
    } finally {
      if (mounted) {
        setState(() {
          _locationLoading = false;
        });
      }
    }
  }

  Future<void> _search(String value) async {
    _searchDebounce?.cancel();

    setState(() {
      _keyword = value.trim();
    });

    await _fetchWorkshops();
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();

    _searchDebounce = Timer(
      const Duration(milliseconds: 500),
      () {
        if (!mounted) return;

        _search(value);
      },
    );
  }

  Future<void> _setDistanceFilter(double? km) async {
    if (_maxDistanceKm == km) return;

    setState(() {
      _maxDistanceKm = km;
    });

    await _fetchWorkshops();
  }

  void _selectWorkshop(WorkshopModel workshop) {
    setState(() {
      _selected = workshop;
    });

    if (workshop.hasCoordinates) {
      _mapController.move(
        LatLng(workshop.latitude!, workshop.longitude!),
        16.0,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final center = _userLocation != null
        ? LatLng(
            _userLocation!.latitude,
            _userLocation!.longitude,
          )
        : LatLng(
            MapConfig.defaultLat,
            MapConfig.defaultLng,
          );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Cari Bengkel'),
        actions: [
          IconButton(
            tooltip: 'Muat ulang daftar bengkel',
            onPressed: _loading ? null : _fetchWorkshops,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),

      // Ikon lokasi tetap terlihat selama proses pencarian GPS.
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _locationLoading
            ? null
            : () => _resolveLocation(),
        icon: const Icon(
          Icons.my_location,
          size: 22,
        ),
        label: Text(
          _locationLoading ? 'Mencari lokasi' : 'Lokasi Saya',
        ),
      ),

      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: 'Cari nama atau alamat bengkel',
                border: const OutlineInputBorder(),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        tooltip: 'Hapus pencarian',
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          _searchController.clear();
                          _search('');
                        },
                      )
                    : null,
              ),
              onChanged: _onSearchChanged,
              onSubmitted: _search,
            ),
          ),

          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 4,
            ),
            child: Row(
              children: [
                const Text(
                  'Jarak: ',
                  style: TextStyle(fontSize: 13),
                ),
                Wrap(
                  spacing: 6,
                  children: [
                    _distanceChip('Semua', null),
                    _distanceChip('5 km', 5),
                    _distanceChip('10 km', 10),
                    _distanceChip('25 km', 25),
                  ],
                ),
              ],
            ),
          ),

          if (_locationError != null)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 2,
              ),
              child: Text(
                _locationError!,
                style: const TextStyle(
                  color: Colors.orange,
                  fontSize: 12,
                ),
              ),
            ),

          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Material(
                color: Colors.red.shade50,
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.error_outline,
                        color: Colors.red,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _error!,
                          style: const TextStyle(
                            color: Colors.redAccent,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Coba lagi',
                        onPressed: _fetchWorkshops,
                        icon: const Icon(Icons.refresh),
                      ),
                    ],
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
                    initialCenter: center,
                    initialZoom: MapConfig.defaultZoom,
                    minZoom: MapConfig.minZoom,
                    maxZoom: MapConfig.maxZoom,
                    interactionOptions: const InteractionOptions(
                      flags: InteractiveFlag.all,
                    ),
                  ),
                  children: [
                    TileLayer(
                      urlTemplate: MapConfig.tileUrlTemplate,
                      userAgentPackageName: 'com.motocare.app',
                    ),

                    if (_userLocation != null)
                      MarkerLayer(
                        markers: [
                          Marker(
                            point: LatLng(
                              _userLocation!.latitude,
                              _userLocation!.longitude,
                            ),
                            width: 40,
                            height: 40,
                            child: const Icon(
                              Icons.my_location,
                              color: Colors.blue,
                              size: 32,
                            ),
                          ),
                        ],
                      ),

                    MarkerLayer(
                      markers: _workshops
                          .where((w) => w.hasCoordinates)
                          .map(
                            (w) => Marker(
                              point: LatLng(
                                w.latitude!,
                                w.longitude!,
                              ),
                              width: 44,
                              height: 44,
                              child: GestureDetector(
                                onTap: () => _selectWorkshop(w),
                                child: Icon(
                                  Icons.location_on,
                                  color: _selected?.id == w.id
                                      ? Colors.blue
                                      : Colors.redAccent,
                                  size: 40,
                                ),
                              ),
                            ),
                          )
                          .toList(),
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

                if (_loading)
                  const Center(
                    child: Card(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: CircularProgressIndicator(),
                      ),
                    ),
                  ),

                if (!_loading &&
                    _workshops.isEmpty &&
                    _error == null)
                  Positioned(
                    top: 12,
                    left: 12,
                    right: 12,
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(
                          _keyword.isNotEmpty
                              ? 'Tidak ditemukan bengkel dengan kata kunci "$_keyword".'
                              : 'Belum ada bengkel terdaftar di MotoCare.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ),

                if (_selected != null)
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 12,
                    child: _WorkshopDetailCard(
                      workshop: _selected!,
                      userLocation: _userLocation,
                      onClose: () {
                        setState(() {
                          _selected = null;
                        });
                      },
                    ),
                  ),
              ],
            ),
          ),

          SizedBox(
            height: 180,
            child: _loading && _workshops.isEmpty
                ? const Center(
                    child: Text('Memuat daftar bengkel...'),
                  )
                : _workshops.isEmpty
                    ? const Center(
                        child: Text(
                          'Tidak ada bengkel yang ditemukan.',
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                        ),
                        itemCount: _workshops.length,
                        separatorBuilder: (_, _) =>
                            const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final workshop = _workshops[index];

                          final distance = workshop.distanceTo(
                            _userLocation?.latitude,
                            _userLocation?.longitude,
                          );

                          return ListTile(
                            leading: Icon(
                              workshop.hasCoordinates
                                  ? Icons.location_on
                                  : Icons.location_off,
                              color: workshop.hasCoordinates
                                  ? Colors.redAccent
                                  : Colors.grey,
                            ),
                            title: Text(workshop.name),
                            subtitle: Text(
                              workshop.hasCoordinates &&
                                      distance != null
                                  ? '${workshop.address} • ${_formatDistance(distance)}'
                                  : workshop.address,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: const Icon(
                              Icons.chevron_right,
                            ),
                            selected: _selected?.id == workshop.id,
                            onTap: () {
                              _selectWorkshop(workshop);
                            },
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }

  Widget _distanceChip(String label, double? km) {
    final selected = _maxDistanceKm == km;

    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => _setDistanceFilter(km),
    );
  }

  String _formatDistance(double meters) {
    if (meters < 1000) {
      return '${meters.toStringAsFixed(0)} m';
    }

    return '${(meters / 1000).toStringAsFixed(1)} km';
  }
}

class _WorkshopDetailCard extends StatelessWidget {
  final WorkshopModel workshop;
  final UserLocation? userLocation;
  final VoidCallback onClose;

  const _WorkshopDetailCard({
    required this.workshop,
    required this.userLocation,
    required this.onClose,
  });

  Future<void> _openNavigation(BuildContext context) async {
    final lat = workshop.latitude;
    final lng = workshop.longitude;

    final isValid = lat != null &&
        lng != null &&
        lat.isFinite &&
        lng.isFinite &&
        lat >= -90 &&
        lat <= 90 &&
        lng >= -180 &&
        lng <= 180;
    if (!isValid) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Koordinat bengkel tidak valid.')),
      );
      return;
    }

    var startLat = userLocation?.latitude;
    var startLng = userLocation?.longitude;
    if (startLat == null || startLng == null) {
      final last = await LocationService.instance.getLastKnownPosition();
      startLat = last?.latitude;
      startLng = last?.longitude;
    }

    bool launched = false;
    try {
      final geoUri = buildGeoNavigationUri(lat, lng, label: workshop.name);
      launched = await launchUrl(geoUri, mode: LaunchMode.externalApplication);
    } catch (_) {
      launched = false;
    }

    final osmUri = Uri.parse(
      buildOsmDirectionsUrl(
        startLat: startLat,
        startLng: startLng,
        endLat: lat,
        endLng: lng,
      ),
    );

    if (!launched) {
      try {
        launched = await launchUrl(osmUri, mode: LaunchMode.externalApplication);
      } catch (_) {
        launched = false;
      }
    }

    if (!launched) {
      try {
        launched = await launchUrl(osmUri, mode: LaunchMode.platformDefault);
      } catch (_) {
        launched = false;
      }
    }

    if (!launched && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Gagal membuka navigasi. Pastikan aplikasi peta atau browser tersedia.',
          ),
        ),
      );
    }
  }

  Future<String?> _resolveOnlineUserId() async {
    final live = SupabaseService.instance?.client.auth.currentUser?.id;
    if (live != null && live.isNotEmpty) return live;
    return ModeService.instance.getOnlineUserId();
  }

  Future<void> _openBooking(BuildContext context) async {
    final onlineUserId = await _resolveOnlineUserId();
    if (!context.mounted) return;
    if (onlineUserId == null || onlineUserId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Login online terlebih dahulu untuk membuat booking.'),
        ),
      );
      return;
    }
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => BookingFormScreen(
          userId: onlineUserId,
          workshopId: workshop.id,
        ),
      ),
    );
    if (created == true && context.mounted) {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => BookingListUserScreen(userId: onlineUserId),
        ),
      );
    }
  }

  Future<void> _openChat(BuildContext context) async {
    final onlineUserId = await _resolveOnlineUserId();
    if (!context.mounted) return;
    if (onlineUserId == null || onlineUserId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Login online terlebih dahulu untuk memulai chat.'),
        ),
      );
      return;
    }
    if (workshop.ownerId == onlineUserId) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Anda adalah pemilik bengkel ini. Gunakan Mode Owner untuk membalas chat pelanggan.',
          ),
        ),
      );
      return;
    }
    try {
      final conv = await ConversationRepository().getOrCreate(
        userId: onlineUserId,
        workshopId: workshop.id,
      );
      if (!context.mounted) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => ChatScreen(
            conversationId: conv.id,
            currentUserId: onlineUserId,
            title: 'Chat: ${workshop.name}',
            peerName: workshop.name,
            peerSubtitle: 'Bengkel',
          ),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal membuka chat bengkel: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final distance = workshop.distanceTo(
      userLocation?.latitude,
      userLocation?.longitude,
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    workshop.name,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(workshop.address),

                  if (workshop.description != null &&
                      workshop.description!.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        workshop.description!,
                        style: const TextStyle(
                          color: Colors.black54,
                          fontSize: 12,
                        ),
                      ),
                    ),

                  if (workshop.operatingHours != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        'Jam: ${workshop.operatingHours}',
                      ),
                    ),

                  if (workshop.phoneNumber != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        'Tel: ${workshop.phoneNumber}',
                      ),
                    ),

                  if (distance != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        'Jarak: ${(distance / 1000).toStringAsFixed(1)} km',
                        style: const TextStyle(
                          color: Colors.black54,
                        ),
                      ),
                    ),

                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (workshop.hasCoordinates)
                          ElevatedButton.icon(
                            onPressed: () => _openNavigation(context),
                            icon: const Icon(Icons.navigation),
                            label: const Text('Navigasi'),
                          ),
                        FilledButton.tonalIcon(
                          onPressed: () => _openBooking(context),
                          icon: const Icon(Icons.event_available),
                          label: const Text('Booking'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _openChat(context),
                          icon: const Icon(Icons.chat_bubble_outline),
                          label: const Text('Chat'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.close),
              onPressed: onClose,
            ),
          ],
        ),
      ),
    );
  }
}
