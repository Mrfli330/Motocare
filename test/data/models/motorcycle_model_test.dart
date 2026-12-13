import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/data/models/motorcycle_model.dart';

void main() {
  group('MotorcycleModel.fromJson', () {
    test('memetakan kolom snake_case dari tabel motorcycles', () {
      final m = MotorcycleModel.fromJson({
        'id': '11111111-1111-1111-1111-111111111111',
        'user_id': '22222222-2222-2222-2222-222222222222',
        'brand': 'Honda',
        'model': 'Beat',
        'year': 2022,
        'license_plate': 'B 1234 XYZ',
        'odometer': 15000,
        'created_at': '2026-12-08T00:00:00+00:00',
        'updated_at': null,
      });

      expect(m.id, '11111111-1111-1111-1111-111111111111');
      expect(m.userId, '22222222-2222-2222-2222-222222222222');
      expect(m.brand, 'Honda');
      expect(m.model, 'Beat');
      expect(m.year, 2022);
      expect(m.licensePlate, 'B 1234 XYZ');
      expect(m.odometer, 15000);
      expect(m.updatedAt, isNull);
    });

    test('nilai odometer null atau bukan angka jatuh ke 0', () {
      final m = MotorcycleModel.fromJson({
        'id': 'a',
        'user_id': 'b',
        'brand': 'Yamaha',
        'model': 'Mio',
        'year': 2021,
        'license_plate': 'N 1',
        'odometer': null,
      });

      expect(m.odometer, 0);
    });
  });

  group('MotorcycleModel.displayName', () {
    test('menggabungkan brand dan model', () {
      final m = MotorcycleModel(
        id: 'a',
        userId: 'b',
        brand: 'Honda',
        model: 'Vario 160',
        year: 2023,
        licensePlate: 'B 9',
        odometer: 100,
      );

      expect(m.displayName, 'Honda Vario 160');
    });
  });

  group('MotorcycleModel.toInsertMap', () {
    test('tidak menyertakan id dan created_at', () {
      final m = MotorcycleModel(
        id: 'a',
        userId: 'b',
        brand: 'Honda',
        model: 'Beat',
        year: 2022,
        licensePlate: 'B 1',
        odometer: 10,
        createdAt: DateTime.utc(2026, 1, 1),
      );

      final map = m.toInsertMap();
      expect(map.containsKey('id'), isFalse);
      expect(map.containsKey('created_at'), isFalse);
      expect(map['brand'], 'Honda');
      expect(map['model'], 'Beat');
      expect(map['year'], 2022);
      expect(map['license_plate'], 'B 1');
      expect(map['odometer'], 10);
      expect(map['user_id'], 'b');
    });
  });
}
