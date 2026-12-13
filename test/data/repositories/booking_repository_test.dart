import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/data/models/booking_model.dart';
import 'package:motocare/data/repositories/booking_repository.dart';

BookingModel booking({
  String id = 'b1',
  String userId = 'u1',
  String workshopId = 'w1',
  String motorcycleId = 'm1',
  BookingStatus status = BookingStatus.pending,
  DateTime? proposedDate,
  DateTime? scheduled,
}) =>
    BookingModel(
      id: id,
      userId: userId,
      workshopId: workshopId,
      motorcycleId: motorcycleId,
      serviceRequestId: null,
      scheduledDate: scheduled ?? DateTime.parse('2026-12-10T09:00:00Z'),
      notes: null,
      status: status,
      proposedDate: proposedDate,
      createdAt: null,
      updatedAt: null,
    );

void main() {
  group('BookingRepository offline', () {
    test('isOnline false when client null', () {
      expect(BookingRepository().isOnline, false);
    });

    test('listForUser empty when offline', () async {
      expect(await BookingRepository().listForUser('u1'), isEmpty);
    });

    test('listForWorkshop empty when offline', () async {
      expect(await BookingRepository().listForWorkshop('w1'), isEmpty);
    });

    test('create throws when offline', () {
      expect(() => BookingRepository().create(booking()),
          throwsA(isA<Exception>()));
    });

    test('updateStatus throws when offline', () {
      expect(
        () => BookingRepository()
            .updateStatus(bookingId: 'b1', status: BookingStatus.accepted),
        throwsA(isA<Exception>()),
      );
    });

    test('cancelMga throws when offline', () {
      expect(
        () => BookingRepository().updateStatus(
          bookingId: 'b1',
          status: BookingStatus.rescheduleRequested,
          proposedDate: DateTime.parse('2026-12-12T09:00:00Z'),
        ),
        throwsA(isA<Exception>()),
      );
    });
  });

  group('BookingRepository conflict validation', () {
    test('conflict detected when same day booking accepted/pending', () {
      final existing = [
        booking(id: 'b0', status: BookingStatus.accepted),
      ];
      final conflict = BookingRepository.hasActiveConflict(
        existing: existing,
        candidate: booking(id: 'b1', status: BookingStatus.pending),
      );
      expect(conflict, true);
    });

    test('no conflict when existing booking rejected', () {
      final existing = [
        booking(id: 'b0', status: BookingStatus.rejected),
      ];
      expect(
        BookingRepository.hasActiveConflict(
          existing: existing,
          candidate: booking(id: 'b1'),
        ),
        false,
      );
    });

    test('no conflict when same day but different id is candidate itself', () {
      final existing = [
        booking(id: 'b1', status: BookingStatus.accepted),
      ];
      expect(
        BookingRepository.hasActiveConflict(
          existing: existing,
          candidate: booking(id: 'b1', status: BookingStatus.pending),
        ),
        false,
      );
    });
  });
}