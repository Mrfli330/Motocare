import 'package:motocare/data/models/reminder_model.dart';

class ReminderCalculator {
  static String calculateStatus(
    ReminderModel reminder, {
    DateTime? referenceDate,
  }) {
    final now = referenceDate ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    if (reminder.status == 'Selesai') {
      return 'Selesai';
    }

    if (reminder.targetDate != null && reminder.targetDate!.trim().isNotEmpty) {
      // Ambil bagian tanggal saja (YYYY-MM-DD) untuk menghindari
      // pergeseran akibat komponen waktu / UTC.
      final datePart = reminder.targetDate!.trim().split('T').first;
      final target = DateTime.tryParse(datePart);
      if (target != null) {
        final targetDate = DateTime(target.year, target.month, target.day);
        final diff = targetDate.difference(today).inDays;

        if (diff < 0) {
          return 'Terlewat';
        } else if (diff == 0) {
          return 'Hari Ini';
        } else {
          return 'Akan Datang';
        }
      }
    }

    if (reminder.targetOdometer != null && reminder.targetOdometer! > 0) {
      // For kilometer-based reminders, status depends on current odometer
      // This would require passing current vehicle odometer value
      return 'Akan Datang';
    }

    return 'Akan Datang';
  }

  static bool isUrgent(
    ReminderModel reminder, {
    int daysThreshold = 3,
    DateTime? referenceDate,
  }) {
    final now = referenceDate ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    if (reminder.targetDate != null) {
      final target = DateTime.tryParse(reminder.targetDate!);
      if (target != null) {
        final targetDate = DateTime(target.year, target.month, target.day);
        final diff = targetDate.difference(today).inDays;

        // Urgent if within threshold and not yet overdue
        return diff >= 0 && diff <= daysThreshold;
      }
    }

    return false;
  }

  static List<ReminderModel> filterByStatus(
    List<ReminderModel> reminders,
    String status,
  ) {
    return reminders.where((r) => r.status == status).toList();
  }

  static List<ReminderModel> sortByDate(List<ReminderModel> reminders) {
    return reminders..sort((a, b) {
      if (a.targetDate != null && b.targetDate != null) {
        return DateTime.tryParse(a.targetDate!)!
            .compareTo(DateTime.tryParse(b.targetDate!)!);
      }
      if (a.targetDate != null) return -1;
      if (b.targetDate != null) return 1;
      return 0;
    });
  }

  static int countUrgent(
    List<ReminderModel> reminders, {
    int daysThreshold = 3,
    DateTime? referenceDate,
  }) {
    return reminders
        .where(
          (r) => isUrgent(
            r,
            daysThreshold: daysThreshold,
            referenceDate: referenceDate,
          ),
        )
        .length;
  }
}
