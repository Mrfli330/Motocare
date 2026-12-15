import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/features/workshops/routing_service.dart';

void main() {
  group('RoutingService navigation URLs', () {
    test('buildGeoNavigationUri builds valid geo URI with label', () {
      final uri = buildGeoNavigationUri(
        -1.265386,
        116.8312,
        label: 'Haris Bengkel',
      );
      expect(uri.scheme, 'geo');
      expect(uri.path, '-1.265386,116.8312');
      expect(uri.queryParameters['q'], '-1.265386,116.8312(Haris Bengkel)');
    });

    test('buildGeoNavigationUri rejects invalid coordinates', () {
      expect(
        () => buildGeoNavigationUri(95.0, 116.8),
        throwsArgumentError,
      );
      expect(
        () => buildGeoNavigationUri(-1.2, 200.0),
        throwsArgumentError,
      );
    });

    test('buildOsmDirectionsUrl returns visual OSM directions page', () {
      final url = buildOsmDirectionsUrl(
        startLat: -1.25,
        startLng: 116.82,
        endLat: -1.26,
        endLng: 116.83,
      );
      expect(
        url,
        'https://www.openstreetmap.org/directions?engine=fossgis_osrm_car&route=-1.25,116.82;-1.26,116.83',
      );
    });
  });
}
