import 'package:motocare/data/models/reminder_model.dart';

class ReminderCalculator {
  static String calculateStatus(
    ReminderModel reminder, {
    DateTime? referenceDate,
    int? currentOdometer,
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
      if (currentOdometer != null && currentOdometer > 0) {
        if (currentOdometer > reminder.targetOdometer!) {
          return 'Terlewat';
        } else if (currentOdometer == reminder.targetOdometer!) {
          return 'Hari Ini';
        }
      }
      return 'Akan Datang';
    }

    return 'Akan Datang';
  }

  static bool isUrgent(
    ReminderModel reminder, {
    int daysThreshold = 3,
    DateTime? referenceDate,
    int? currentOdometer,
    int odometerThreshold = 200,
  }) {
    if (reminder.status == 'Selesai') return false;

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

    if (reminder.targetOdometer != null &&
        reminder.targetOdometer! > 0 &&
        currentOdometer != null &&
        currentOdometer > 0) {
      final remainingKm = reminder.targetOdometer! - currentOdometer;
      return remainingKm >= 0 && remainingKm <= odometerThreshold;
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
      final da = a.targetDate != null ? DateTime.tryParse(a.targetDate!) : null;
      final db = b.targetDate != null ? DateTime.tryParse(b.targetDate!) : null;
      if (da != null && db != null) {
        return da.compareTo(db);
      }
      if (da != null) return -1;
      if (db != null) return 1;
      return 0;
    });
  }

  static int countUrgent(
    List<ReminderModel> reminders, {
    int daysThreshold = 3,
    DateTime? referenceDate,
    int? currentOdometer,
    int odometerThreshold = 200,
  }) {
    return reminders
        .where(
          (r) => isUrgent(
            r,
            daysThreshold: daysThreshold,
            referenceDate: referenceDate,
            currentOdometer: currentOdometer,
            odometerThreshold: odometerThreshold,
          ),
        )
        .length;
  }
}
