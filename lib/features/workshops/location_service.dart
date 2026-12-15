// ignore_for_file: public_member_api_docs

import 'dart:async';

import 'package:geolocator/geolocator.dart';

/// Status lokasi pengguna beserta pesan yang mudah dipahami.
enum LocationStatus {
  /// Lokasi berhasil diperoleh.
  granted,

  /// Izin lokasi ditolak (permanen atau tidak).
  denied,

  /// Izin ditolak permanen — perlu dibuka lewat Pengaturan.
  deniedForever,

  /// GPS/layanan lokasi perangkat dimatikan.
  serviceDisabled,

  /// Gagal mengambil posisi (mis. tidak ada sinyal GPS).
  failure,
}

/// Hasil pengambilan lokasi pengguna.
class UserLocation {
  final double latitude;
  final double longitude;
  final double? accuracy;

  const UserLocation({
    required this.latitude,
    required this.longitude,
    this.accuracy,
  });
}

/// Wrapper geolocator dengan penanganan error yang eksplisit.
class LocationService {
  LocationService._();

  static final LocationService instance = LocationService._();

  /// Apakah layanan lokasi perangkat aktif.
  Future<bool> isServiceEnabled() => Geolocator.isLocationServiceEnabled();

  /// Status izin lokasi saat ini.
  Future<LocationPermission> checkPermission() => Geolocator.checkPermission();

  /// Minta izin lokasi secara eksplisit oleh pengguna.
  Future<LocationPermission> requestPermission() =>
      Geolocator.requestPermission();

  /// Ambil posisi saat ini.
  ///
  /// Mengembalikan `null` bila GPS mati atau izin ditolak; error lain dilempar
  /// agar caller bisa membedakan kondisi.
  Future<UserLocation?> getCurrentPosition({
    LocationAccuracy accuracy = LocationAccuracy.high,
  }) async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return null;

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return null;
    }

    final position = await Geolocator.getCurrentPosition(
      locationSettings: LocationSettings(accuracy: accuracy),
    );
    return UserLocation(
      latitude: position.latitude,
      longitude: position.longitude,
      accuracy: position.accuracy,
    );
  }

  /// Ambil posisi terakhir yang tersimpan pada perangkat (jika ada),
  /// tanpa menunggu kunci GPS baru. Mengembalikan `null` jika tidak tersedia.
  Future<UserLocation?> getLastKnownPosition() async {
    try {
      final position = await Geolocator.getLastKnownPosition();
      if (position == null) return null;
      return UserLocation(
        latitude: position.latitude,
        longitude: position.longitude,
        accuracy: position.accuracy,
      );
    } catch (_) {
      return null;
    }
  }

  /// Ambil posisi dengan menormalisasi seluruh kondisi gagal menjadi status.
  Future<LocationResult> resolveLocation() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return const LocationResult.failure(
          LocationStatus.serviceDisabled,
          'GPS tidak aktif. Aktifkan lokasi perangkat untuk melihat bengkel terdekat.',
        );
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.deniedForever) {
        return const LocationResult.failure(
          LocationStatus.deniedForever,
          'Izin lokasi ditolak permanen. Aktifkan lewat Pengaturan aplikasi.',
        );
      }
      if (permission == LocationPermission.denied) {
        return const LocationResult.failure(
          LocationStatus.denied,
          'Izin lokasi ditolak. Gunakan pencarian manual untuk menemukan bengkel.',
        );
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 12),
        ),
      );
      return LocationResult.success(
        UserLocation(
          latitude: position.latitude,
          longitude: position.longitude,
          accuracy: position.accuracy,
        ),
      );
    } on TimeoutException {
      final last = await getLastKnownPosition();
      if (last != null) {
        return LocationResult.success(last);
      }
      return const LocationResult.failure(
        LocationStatus.failure,
        'Waktu pengambilan lokasi habis. Coba lagi di area dengan sinyal GPS.',
      );
    } on LocationServiceDisabledException {
      return const LocationResult.failure(
        LocationStatus.serviceDisabled,
        'GPS tidak aktif. Aktifkan lokasi perangkat untuk melihat bengkel terdekat.',
      );
    } catch (_) {
      final last = await getLastKnownPosition();
      if (last != null) {
        return LocationResult.success(last);
      }
      return const LocationResult.failure(
        LocationStatus.failure,
        'Gagal mendapatkan lokasi. Cari bengkel dengan pencarian manual.',
      );
    }
  }
}

/// Hasil resolusi lokasi yang discriminated.
class LocationResult {
  final LocationStatus status;
  final UserLocation? location;
  final String message;

  const LocationResult.success(this.location)
    : status = LocationStatus.granted,
      message = 'Lokasi berhasil diperoleh.';

  const LocationResult.failure(this.status, this.message) : location = null;

  bool get isSuccess => status == LocationStatus.granted;
}
