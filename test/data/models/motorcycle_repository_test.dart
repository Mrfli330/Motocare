import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/data/models/motorcycle_model.dart';
import 'package:motocare/data/repositories/motorcycle_repository.dart';

void main() {
  group('MotorcycleRepository (offline, client=null)', () {
    final repo = MotorcycleRepository();

    test('isOnline false saat Supabase tidak terkonfigurasi', () {
      expect(repo.isOnline, isFalse);
    });

    test('listMine mengembalikan daftar kosong saat offline', () async {
      final list = await repo.listMine();
      expect(list, isEmpty);
    });

    test('add melempar exception saat offline', () async {
      final model = MotorcycleModel(
        id: '1',
        userId: 'u1',
        brand: 'Honda',
        model: 'Beat',
        year: 2022,
        licensePlate: 'B 1',
        odometer: 10,
      );
      expect(
        () => repo.add(model),
        throwsA(isA<Exception>()),
      );
    });

    test('update melempar exception saat offline', () async {
      expect(
        () => repo.update(id: 'x', fields: {'brand': 'Yamaha'}),
        throwsA(isA<Exception>()),
      );
    });

    test('delete melempar exception saat offline', () async {
      expect(
        () => repo.delete('x'),
        throwsA(isA<Exception>()),
      );
    });
  });
}
