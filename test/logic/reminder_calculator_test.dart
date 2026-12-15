import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/data/models/reminder_model.dart';
import 'package:motocare/logic/reminder_calculator.dart';

void main() {
  group('ReminderCalculator Tests', () {
    test('calculateStatus returns Terlewat for past target date', () {
      final refDate = DateTime(2026, 11, 8);
      final reminder = ReminderModel(
        userId: 1,
        title: 'Test',
        targetDate: '2026-11-05',
        status: 'Akan Datang',
        createdAt: '2026-11-01',
      );
      final status = ReminderCalculator.calculateStatus(
        reminder,
        referenceDate: refDate,
      );
      expect(status, 'Terlewat');
    });

    test('calculateStatus returns Hari Ini for today target date', () {
      final refDate = DateTime(2026, 11, 8);
      final reminder = ReminderModel(
        userId: 1,
        title: 'Test',
        targetDate: '2026-11-08',
        status: 'Akan Datang',
        createdAt: '2026-11-01',
      );
      final status = ReminderCalculator.calculateStatus(
        reminder,
        referenceDate: refDate,
      );
      expect(status, 'Hari Ini');
    });

    test('calculateStatus returns Akan Datang for future target date', () {
      final refDate = DateTime(2026, 11, 8);
      final reminder = ReminderModel(
        userId: 1,
        title: 'Test',
        targetDate: '2026-11-12',
        status: 'Akan Datang',
        createdAt: '2026-11-01',
      );
      final status = ReminderCalculator.calculateStatus(
        reminder,
        referenceDate: refDate,
      );
      expect(status, 'Akan Datang');
    });

    test(
      'calculateStatus returns Selesai if status is Selesai regardless of date',
      () {
        final refDate = DateTime(2026, 11, 8);
        final reminder = ReminderModel(
          userId: 1,
          title: 'Test',
          targetDate: '2026-11-05',
          status: 'Selesai',
          createdAt: '2026-11-01',
        );
        final status = ReminderCalculator.calculateStatus(
          reminder,
          referenceDate: refDate,
        );
        expect(status, 'Selesai');
      },
    );

    test('isUrgent returns true for today or within threshold', () {
      final refDate = DateTime(2026, 11, 8);
      final reminderToday = ReminderModel(
        userId: 1,
        title: 'Test',
        targetDate: '2026-11-08',
        status: 'Hari Ini',
        createdAt: '2026-11-01',
      );
      final reminderSoon = ReminderModel(
        userId: 1,
        title: 'Test',
        targetDate: '2026-11-10',
        status: 'Akan Datang',
        createdAt: '2026-11-01',
      );
      final reminderFar = ReminderModel(
        userId: 1,
        title: 'Test',
        targetDate: '2026-11-20',
        status: 'Akan Datang',
        createdAt: '2026-11-01',
      );

      expect(
        ReminderCalculator.isUrgent(
          reminderToday,
          daysThreshold: 3,
          referenceDate: refDate,
        ),
        true,
      );
      expect(
        ReminderCalculator.isUrgent(
          reminderSoon,
          daysThreshold: 3,
          referenceDate: refDate,
        ),
        true,
      );
      expect(
        ReminderCalculator.isUrgent(
          reminderFar,
          daysThreshold: 3,
          referenceDate: refDate,
        ),
        false,
      );
    });

    test('calculateStatus evaluates odometer reminders when currentOdometer given', () {
      final rem = ReminderModel(
        userId: 1,
        title: 'Ganti Oli',
        targetOdometer: 10000,
        status: 'Akan Datang',
        createdAt: '2026-11-01',
      );
      expect(
        ReminderCalculator.calculateStatus(rem, currentOdometer: 9500),
        'Akan Datang',
      );
      expect(
        ReminderCalculator.calculateStatus(rem, currentOdometer: 10000),
        'Hari Ini',
      );
      expect(
        ReminderCalculator.calculateStatus(rem, currentOdometer: 10200),
        'Terlewat',
      );
      expect(
        ReminderCalculator.isUrgent(rem, currentOdometer: 9850),
        true,
      );
      expect(
        ReminderCalculator.isUrgent(rem, currentOdometer: 9000),
        false,
      );
    });

    test('sortByDate handles malformed dates without throwing', () {
      final list = [
        ReminderModel(
          userId: 1,
          title: 'Invalid',
          targetDate: 'not-a-date',
          status: 'Akan Datang',
          createdAt: '2026-11-01',
        ),
        ReminderModel(
          userId: 1,
          title: 'Valid',
          targetDate: '2026-11-10',
          status: 'Akan Datang',
          createdAt: '2026-11-01',
        ),
      ];
      final sorted = ReminderCalculator.sortByDate(list);
      expect(sorted.first.title, 'Valid');
    });
  });
}
