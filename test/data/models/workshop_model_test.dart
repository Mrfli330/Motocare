// ignore_for_file: public_member_api_docs

import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/data/models/workshop_model.dart';

void main() {
  group('WorkshopModel', () {
    test('parse coordinates', () {
      final w = WorkshopModel.fromJson({
        'id': '123',
        'owner_id': 'owner-1',
        'name': 'Bengkel Test',
        'description': 'Deskripsi',
        'address': 'Jl. Merdeka No.1',
        'latitude': -6.2000,
        'longitude': 106.8166,
        'phone_number': '0812',
        'photo_url': 'https://example.com/a.jpg',
        'operating_hours': '08.00-17.00',
        'is_active': true,
        'created_at': '2026-12-07T00:00:00Z',
        'updated_at': '2026-12-07T00:00:00Z',
      });
      expect(w.hasCoordinates, isTrue);
      final d = w.distanceTo(-6.2000, 106.8166);
      expect(d, equals(0.0));
      final toJson = w.toJson();
      expect(toJson['latitude'], equals(-6.2000));
      expect(toJson['longitude'], equals(106.8166));
    });

    test('null coordinates means no marker', () {
      final w = WorkshopModel.fromJson({
        'id': '124',
        'owner_id': 'owner-1',
        'name': 'Bengkel Kosong',
        'address': 'Jl. Sepi',
        'latitude': null,
        'longitude': null,
        'is_active': true,
      });
      expect(w.hasCoordinates, isFalse);
      expect(w.distanceTo(-6.2, 106.8), isNull);
    });

    test('out of range coordinates invalid', () {
      const w = WorkshopModel(
        id: '125',
        ownerId: 'own',
        name: 'X',
        address: 'Y',
        latitude: 91,
        longitude: 181,
      );
      expect(w.hasCoordinates, isFalse);
    });

    test('distance roughly correct', () {
      const w = WorkshopModel(
        id: '126',
        ownerId: 'own',
        name: 'X',
        address: 'Y',
        latitude: -6.2000,
        longitude: 106.8000,
      );
      final d = w.distanceTo(-6.2100, 106.8100)!;
      expect(d, greaterThan(1000));
      expect(d, lessThan(3000));
    });
  });
}
