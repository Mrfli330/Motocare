// ignore_for_file: public_member_api_docs

import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Konfigurasi tile provider OSM terpusat — mudah diganti tanpa mengubah
/// banyak bagian kode (widget peta membaca dari sini saja).
///
/// Tile source dapat di-override lewat `.env`:
/// `OSM_TILE_URL`, `OSM_TILE_ATTRIBUTION`, `OSM_TILE_ATTRIBUTION_URL`.
class MapConfig {
  MapConfig._();

  /// URL template tile OpenStreetMap publik (HTTPS, untuk development).
  /// Override via `.env` `OSM_TILE_URL` bila memakai penyedia lain.
  static String get tileUrlTemplate =>
      _env('OSM_TILE_URL', 'https://tile.openstreetmap.org/{z}/{x}/{y}.png');

  /// Atribusi wajib — ditampilkan jelas di peta.
  static String get attributionText =>
      _env('OSM_TILE_ATTRIBUTION', '© OpenStreetMap contributors');

  /// Attribution URL yang dilink dari atribusi.
  static String get attributionUrl => _env(
    'OSM_TILE_ATTRIBUTION_URL',
    'https://www.openstreetmap.org/copyright',
  );

  /// Kunci akses token opsional (untuk penyedia berlisensi).
  static String get apiKey => _env('OSM_TILE_API_KEY', '');

  static String _env(String key, String fallback) {
    try {
      final v = dotenv.env[key];
      return (v == null || v.isEmpty) ? fallback : v;
    } catch (_) {
      return fallback;
    }
  }

  /// User-agent identifikasi aplikasi (sesuai kebijakan tile OSM).
  static const String userAgent = 'MotoCare/1.0.0 (Android; flutter_map)';

  /// Kota default (Jakarta) bila lokasi pengguna tidak tersedia.
  static const double defaultLat = -6.2088;
  static const double defaultLng = 106.8456;
  static const double defaultZoom = 13.0;

  /// Batas zoom renderer.
  static const double minZoom = 3.0;
  static const double maxZoom = 18.0;
}
