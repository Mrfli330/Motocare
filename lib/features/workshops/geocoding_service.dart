import 'package:motocare/features/workshops/routing_service.dart';

/// Helper geocoding OSM/Nominatim: mengubah data mentah menjadi URL/aksi
/// yang aman (tanpa request jaringan langsung, mematuhi rate limit 1 req/s
/// karena kita hanya membaut URL).
class GeocodingService {
  GeocodingService._();

  /// URL Nominatim untuk mencari lokasi berdasarkan nama/kota (forward).
  static String forwardSearchUrl(String query) {
    final base = OsmRoutingConfig.nominatimBase;
    final q = Uri.encodeQueryComponent(query);
    return '$base/search?q=$q&format=json&limit=5&accept-language=id';
  }

  /// Bangun URL OSM reverse untuk memilih/verifikasi titik dari lat/lng.
  /// Bila [lat] atau [lng] tidak tersedia, kembalikan `null`.
  static String? geocodeAndPickUrl(String? lat, String? lng) {
    final latD = double.tryParse(lat?.trim() ?? '');
    final lngD = double.tryParse(lng?.trim() ?? '');
    if (latD == null || lngD == null) return null;
    if (!_validLatLng(latD, lngD)) return null;
    return buildOsmPointUrl(latD, lngD);
  }

  static bool _validLatLng(double lat, double lng) =>
      lat >= -90 && lat <= 90 && lng >= -180 && lng <= 180;
}
