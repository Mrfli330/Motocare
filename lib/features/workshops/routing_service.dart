
/// Konfigurasi untuk fitur pencarian lokasi / rute OSM.
/// Tidak menggunakan Google Maps API atau Firebase.
class OsmRoutingConfig {
  OsmRoutingConfig._();

  /// URL OSRM untuk routing mobil gratis.
  static const String osrmCarUrl =
      'https://routing.openstreetmap.de/routed-car/route/v1/driving';

  /// Base URL OpenStreetMap.
  static const String osmBase = 'https://www.openstreetmap.org';

  /// Base URL Nominatim.
  static const String nominatimBase =
      'https://nominatim.openstreetmap.org';
}

/// Memeriksa apakah koordinat berada dalam rentang geografis yang valid.
bool _isValidCoordinate(double lat, double lng) {
  return lat.isFinite &&
      lng.isFinite &&
      lat >= -90 &&
      lat <= 90 &&
      lng >= -180 &&
      lng <= 180;
}

/// Memastikan koordinat valid sebelum membangun URL.
void _validateCoordinate(double lat, double lng) {
  if (!_isValidCoordinate(lat, lng)) {
    throw ArgumentError(
      'Koordinat tidak valid: latitude=$lat, longitude=$lng',
    );
  }
}

/// Format angka koordinat secara konsisten.
String _formatCoordinate(double value) {
  return value.toString();
}

/// Bangun URL rute OSRM (mobil) antara dua titik.
///
/// PENTING:
/// OSRM menggunakan urutan longitude,latitude,
/// bukan latitude,longitude.
///
/// Jika koordinat awal tidak tersedia, gunakan link titik tujuan OSM.
String buildRoutingUrl({
  required double? startLat,
  required double? startLng,
  required double endLat,
  required double endLng,
}) {
  _validateCoordinate(endLat, endLng);

  final hasStart = startLat != null && startLng != null;

  if (!hasStart) {
    return buildOsmPointUrl(endLat, endLng);
  }

  _validateCoordinate(startLat, startLng);

  final startCoordinate =
      '${_formatCoordinate(startLng)},${_formatCoordinate(startLat)}';

  final endCoordinate =
      '${_formatCoordinate(endLng)},${_formatCoordinate(endLat)}';

  return '${OsmRoutingConfig.osrmCarUrl}/'
      '$startCoordinate;$endCoordinate?overview=false';
}

/// Bangun URL OpenStreetMap untuk melihat titik tujuan saja.
///
/// Parameter mlat dan mlon memang menggunakan:
/// mlat = latitude
/// mlon = longitude
String buildOsmPointUrl(double lat, double lng) {
  _validateCoordinate(lat, lng);

  final latStr = _formatCoordinate(lat);
  final lngStr = _formatCoordinate(lng);

  return '${OsmRoutingConfig.osmBase}/'
      '?mlat=$latStr&mlon=$lngStr'
      '#map=17/$latStr/$lngStr';
}

/// Bangun URL Nominatim reverse geocoding.
String buildNominatimReverseUrl(double lat, double lng) {
  _validateCoordinate(lat, lng);

  final latStr = _formatCoordinate(lat);
  final lngStr = _formatCoordinate(lng);

  return '${OsmRoutingConfig.nominatimBase}/reverse'
      '?lat=$latStr&lon=$lngStr'
      '&format=json&accept-language=id';
}

/// Memeriksa apakah URL menggunakan protokol HTTP atau HTTPS.
bool isHttpUrl(String url) {
  final uri = Uri.tryParse(url);

  return uri != null &&
      (uri.scheme == 'http' || uri.scheme == 'https') &&
      uri.host.isNotEmpty;
}

/// Alias untuk kompatibilitas dengan kode lama.
class RoutingService {
  RoutingService._();

  static String buildCarRouteUrl({
    double? startLat,
    double? startLng,
    required double endLat,
    required double endLng,
  }) {
    return buildRoutingUrl(
      startLat: startLat,
      startLng: startLng,
      endLat: endLat,
      endLng: endLng,
    );
  }
}

/// Memverifikasi konfigurasi routing.
void verifyOsmRoutingConfig() {
  assert(OsmRoutingConfig.osmBase.isNotEmpty);
  assert(OsmRoutingConfig.osrmCarUrl.isNotEmpty);
}
