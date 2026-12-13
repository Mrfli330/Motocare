import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/data/models/service_request_model.dart';
import 'package:motocare/data/repositories/service_request_repository.dart';

void main() {
  group('ServiceRequestRepository (offline, client=null)', () {
    final repo = ServiceRequestRepository();

    test('isOnline false saat Supabase tidak terkonfigurasi', () {
      expect(repo.isOnline, isFalse);
    });

    test('listMine mengembalikan daftar kosong saat offline', () async {
      final list = await repo.listMine();
      expect(list, isEmpty);
    });

    test('listForWorkshop mengembalikan daftar kosong saat offline', () async {
      final list = await repo.listForWorkshop('workshop-1');
      expect(list, isEmpty);
    });

    test('add melempar exception saat offline', () async {
      final model = ServiceRequestModel(
        id: '',
        requestNumber: 'REQ-1',
        userId: 'u1',
        workshopId: 'w1',
        motorcycleId: 'm1',
        title: 'Servis',
        description: 'Rutin',
      );
      expect(
        () => repo.add(model),
        throwsA(isA<Exception>()),
      );
    });

    test('updateStatus melempar exception saat offline', () async {
      expect(
        () => repo.updateStatus('req-1', 'in_progress'),
        throwsA(isA<Exception>()),
      );
    });
  });
}
