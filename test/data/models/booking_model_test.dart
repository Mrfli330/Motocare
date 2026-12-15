import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/data/models/booking_model.dart';

void main() {
  group('BookingModel', () {
    test('fromJson parses pending booking', () {
      final m = BookingModel.fromJson({
        'id': 'b1',
        'user_id': 'u1',
        'workshop_id': 'w1',
        'motorcycle_id': 'm1',
        'service_request_id': null,
        'scheduled_date': '2026-12-10T09:00:00Z',
        'notes': 'Servis ringan',
        'status': 'pending',
        'proposed_date': null,
        'created_at': '2026-12-08T00:00:00Z',
        'updated_at': null,
      });
      expect(m.id, 'b1');
      expect(m.userId, 'u1');
      expect(m.workshopId, 'w1');
      expect(m.motorcycleId, 'm1');
      expect(m.serviceRequestId, isNull);
      expect(m.status, BookingStatus.pending);
      expect(m.scheduledDate, isNotNull);
      expect(m.proposedDate, isNull);
    });

    test('status label Indonesian', () {
      expect(BookingStatus.pending.label, 'Menunggu');
      expect(BookingStatus.accepted.label, 'Disetujui');
      expect(BookingStatus.rejected.label, 'Ditolak');
      expect(BookingStatus.rescheduleRequested.label, 'Reschedule');
      expect(BookingStatus.inProgress.label, 'Sedang Dikerjakan');
      expect(BookingStatus.cancelled.label, 'Dibatalkan');
      expect(BookingStatus.completed.label, 'Selesai');
    });

    test('status fromCode handles snake_case', () {
      expect(BookingStatus.fromCode('accepted'), BookingStatus.accepted);
      expect(BookingStatus.fromCode('in_progress'), BookingStatus.inProgress);
      expect(BookingStatus.fromCode('completed'), BookingStatus.completed);
      expect(BookingStatus.fromCode('reschedule_requested'),
          BookingStatus.rescheduleRequested);
    });

    test('canTransitionTo enforces valid workflow order', () {
      expect(BookingStatus.pending.canTransitionTo(BookingStatus.accepted), true);
      expect(BookingStatus.pending.canTransitionTo(BookingStatus.completed), false);
      expect(
        BookingStatus.accepted.canTransitionTo(BookingStatus.inProgress),
        true,
      );
      expect(
        BookingStatus.inProgress.canTransitionTo(BookingStatus.completed),
        true,
      );
      expect(
        BookingStatus.completed.canTransitionTo(BookingStatus.cancelled),
        false,
      );
    });

    test('fromJson parses nested relation display fields', () {
      final m = BookingModel.fromJson({
        'id': 'b2',
        'user_id': 'u1',
        'workshop_id': 'w1',
        'motorcycle_id': 'm1',
        'status': 'in_progress',
        'workshops': {'name': 'Bengkel Jaya'},
        'motorcycles': {
          'brand': 'Honda',
          'model': 'Vario 160',
          'license_plate': 'B 1234 XYZ',
        },
        'profiles': {'full_name': 'Rafi'},
      });
      expect(m.status, BookingStatus.inProgress);
      expect(m.workshopName, 'Bengkel Jaya');
      expect(m.motorcycleName, 'Honda Vario 160 (B 1234 XYZ)');
      expect(m.customerName, 'Rafi');
    });

    test('toInsertMap uses status code pending', () {
      final m = BookingModel(
        id: '',
        userId: 'u1',
        workshopId: 'w1',
        motorcycleId: 'm1',
        serviceRequestId: null,
        scheduledDate: DateTime.parse('2026-12-10T09:00:00Z'),
        notes: 'Servis',
        status: BookingStatus.pending,
        proposedDate: null,
        createdAt: null,
        updatedAt: null,
      );
      final map = m.toInsertMap();
      expect(map['status'], 'pending');
      expect(map['user_id'], 'u1');
      expect(map['workshop_id'], 'w1');
      expect(map['motorcycle_id'], 'm1');
      expect(map.containsKey('service_request_id'), false);
    });

    test('toUpdateStatusMap', () {
      final map = BookingModel.toUpdateStatusMap(
        status: BookingStatus.accepted,
        proposedDate: null,
      );
      expect(map['status'], 'accepted');
      expect(map.containsKey('proposed_date'), false);

      final reschedule = BookingModel.toUpdateStatusMap(
        status: BookingStatus.rescheduleRequested,
        proposedDate: DateTime.parse('2026-12-12T09:00:00Z'),
      );
      expect(reschedule['status'], 'reschedule_requested');
      expect(reschedule['proposed_date'], contains('2026-12-12'));
    });

    test('toUpdateDetailsMap includes editable fields and clearServiceRequest', () {
      final map = BookingModel.toUpdateDetailsMap(
        workshopId: 'w2',
        motorcycleId: 'm2',
        clearServiceRequest: true,
        scheduledDate: DateTime.parse('2026-12-20T10:30:00Z'),
        notes: 'Cek rem & oli',
        status: BookingStatus.pending,
      );
      expect(map['workshop_id'], 'w2');
      expect(map['motorcycle_id'], 'm2');
      expect(map.containsKey('service_request_id'), true);
      expect(map['service_request_id'], isNull);
      expect(map['scheduled_date'], contains('2026-12-20'));
      expect(map['notes'], 'Cek rem & oli');
      expect(map['status'], 'pending');
      expect((map['scheduled_date'] as String).endsWith('Z'), isTrue);
    });

    test('toInsertMap serializes scheduled_date as UTC ISO', () {
      final localDt = DateTime(2026, 12, 20, 15, 30);
      final m = BookingModel(
        id: '',
        userId: 'u1',
        workshopId: 'w1',
        motorcycleId: 'm1',
        scheduledDate: localDt,
        status: BookingStatus.pending,
      );
      final map = m.toInsertMap();
      expect((map['scheduled_date'] as String).endsWith('Z'), isTrue);
      expect(DateTime.parse(map['scheduled_date'] as String).toLocal(), localDt);
    });
  });
}
