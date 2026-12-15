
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

/// Bangun URI `geo:` untuk navigasi native (Google Maps / OsmAnd / aplikasi peta)
/// pada perangkat mobile dengan fallback label bengkel.
Uri buildGeoNavigationUri(double lat, double lng, {String? label}) {
  _validateCoordinate(lat, lng);

  final trimmedLabel = label?.trim() ?? '';
  final q = trimmedLabel.isNotEmpty ? '$lat,$lng($trimmedLabel)' : '$lat,$lng';

  return Uri(
    scheme: 'geo',
    path: '$lat,$lng',
    queryParameters: {'q': q},
  );
}

/// Bangun URL halaman arah visual OpenStreetMap untuk dibuka di browser/aplikasi peta.
///
/// Berbeda dengan endpoint JSON OSRM, parameter `route` pada halaman web
/// OpenStreetMap `/directions` memakai urutan `latitude,longitude;latitude,longitude`.
String buildOsmDirectionsUrl({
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

  final startCoord =
      '${_formatCoordinate(startLat)},${_formatCoordinate(startLng)}';
  final endCoord = '${_formatCoordinate(endLat)},${_formatCoordinate(endLng)}';

  return '${OsmRoutingConfig.osmBase}/directions'
      '?engine=fossgis_osrm_car&route=$startCoord;$endCoord';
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
