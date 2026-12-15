import 'package:motocare/features/workshops/geocoding_service.dart';
import 'package:motocare/features/workshops/routing_service.dart';
import 'package:motocare/features/workshops/workshop_map_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('GeocodingService', () {
    test('geocodeAndPickUrl menghasilkan URL OSM dengan mlat/mlon', () {
      final url = GeocodingService.geocodeAndPickUrl('-6.2088', '106.8456');
      expect(url, contains('-6.2088'));
      expect(url, contains('106.8456'));
      expect(url!.startsWith('http'), true);
      expect(url, contains('mlat='));
      expect(url, contains('mlon='));
    });

    test('geocodeAndPickUrl dengan koordinat null mengembalikan null', () {
      expect(GeocodingService.geocodeAndPickUrl(null, null), isNull);
    });

    test('geocodeAndPickUrl dengan lat null tapi lng ada -> null', () {
      expect(GeocodingService.geocodeAndPickUrl(null, '106.8456'), isNull);
    });

    test('geocodeAndPickUrl dengan lat ada tapi lng null -> null', () {
      expect(GeocodingService.geocodeAndPickUrl('-6.2088', null), isNull);
    });
  });

  group('RoutingService', () {
    test('buildCarRouteUrl menghasilkan URL OSRM car route dengan rute', () {
      final url = RoutingService.buildCarRouteUrl(
        startLat: -6.2088,
        startLng: 106.8456,
        endLat: -6.2156,
        endLng: 106.852,
      );
      expect(url.startsWith('https'), true);
      expect(url, contains('106.8456,-6.2088'));
      expect(url, contains('106.852,-6.2156'));
    });

    test(
      'buildCarRouteUrl dengan start null menghasilkan link titik tujuan saja',
      () {
        final url = RoutingService.buildCarRouteUrl(
          endLat: -6.2088,
          endLng: 106.8456,
        );
        expect(url, contains('-6.2088'));
        expect(url, contains('106.8456'));
        expect(url, contains('mlat='));
        expect(url, contains('mlon='));
      },
    );

    test('buildOsmDirectionsUrl menghasilkan URL OSM directions visual', () {
      final url = buildOsmDirectionsUrl(
        startLat: -6.2088,
        startLng: 106.8456,
        endLat: -6.2156,
        endLng: 106.852,
      );
      expect(url, contains('https://www.openstreetmap.org/directions'));
      expect(url, contains('route=-6.2088,106.8456;-6.2156,106.852'));

      final fallback = buildOsmDirectionsUrl(
        startLat: null,
        startLng: null,
        endLat: -6.2156,
        endLng: 106.852,
      );
      expect(fallback, contains('mlat=-6.2156'));
      expect(fallback, contains('mlon=106.852'));
    });
  });

  group('WorkshopMapService multi-workshop', () {
    test('WorkshopSearchFilter default limit mencakup cabang baru (>= 100)', () {
      const filter = WorkshopSearchFilter();
      expect(filter.limit, greaterThanOrEqualTo(100));
    });

    test('getOwnWorkshops offline mengembalikan list kosong tanpa error', () async {
      final list = await WorkshopMapService(null).getOwnWorkshops('owner-1');
      expect(list, isEmpty);
    });
  });
}
