import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/data/models/service_request_model.dart';

void main() {
  group('ServiceRequestModel', () {
    test('fromJson memetakan kolom snake_case dengan benar', () {
      final json = {
        'id': 'req-1',
        'request_number': 'REQ-20261208-001',
        'user_id': 'user-1',
        'workshop_id': 'workshop-1',
        'motorcycle_id': 'moto-1',
        'title': 'Rem Blong',
        'description': 'Rem depan blong saat hujan',
        'status': 'submitted',
        'created_at': '2026-12-08T10:00:00Z',
      };

      final req = ServiceRequestModel.fromJson(json);

      expect(req.id, 'req-1');
      expect(req.requestNumber, 'REQ-20261208-001');
      expect(req.userId, 'user-1');
      expect(req.workshopId, 'workshop-1');
      expect(req.motorcycleId, 'moto-1');
      expect(req.title, 'Rem Blong');
      expect(req.description, 'Rem depan blong saat hujan');
      expect(req.status, 'submitted');
      expect(req.createdAt?.toIso8601String(), '2026-12-08T10:00:00.000Z');
    });

    test('toInsertMap mengembalikan map tanpa id dan created_at', () {
      final req = ServiceRequestModel(
        id: '',
        requestNumber: 'REQ-1',
        userId: 'u1',
        workshopId: 'w1',
        motorcycleId: 'm1',
        title: 'Servis',
        description: 'Rutin',
        status: 'submitted',
      );

      final map = req.toInsertMap();
      expect(map['request_number'], 'REQ-1');
      expect(map['user_id'], 'u1');
      expect(map['workshop_id'], 'w1');
      expect(map['motorcycle_id'], 'm1');
      expect(map['title'], 'Servis');
      expect(map['description'], 'Rutin');
      expect(map['status'], 'submitted');
      expect(map.containsKey('id'), isFalse);
    });
  });
}
