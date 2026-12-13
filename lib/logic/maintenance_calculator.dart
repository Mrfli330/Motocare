import 'package:motocare/data/models/maintenance_record_model.dart';
import 'package:motocare/core/constants/service_types.dart';

class MaintenanceCalculator {
  /// Filter records by period option.
  /// Supported options:
  /// - "Semua Waktu"
  /// - "Bulan Ini"
  /// - "Tahun Ini"
  /// - "Tanggal Tertentu" (requires [selectedDate])
  /// - "Bulan Tertentu" (requires [selectedMonth] and [selectedYear])
  /// - "Tahun Tertentu" (requires [selectedYear])
  static List<MaintenanceRecord> filterByPeriod(
    List<MaintenanceRecord> records,
    String period, {
    DateTime? referenceDate,
    DateTime? selectedDate,
    int? selectedMonth,
    int? selectedYear,
  }) {
    final now = referenceDate ?? DateTime.now();

    return records.where((r) {
      final date = DateTime.tryParse(r.serviceDate);
      if (date == null) return false;

      if (period == "Bulan Ini") {
        return date.month == now.month && date.year == now.year;
      } else if (period == "Tahun Ini") {
        return date.year == now.year;
      } else if (period == "Tanggal Tertentu") {
        if (selectedDate == null) return true;
        return date.year == selectedDate.year &&
            date.month == selectedDate.month &&
            date.day == selectedDate.day;
      } else if (period == "Bulan Tertentu") {
        if (selectedMonth == null || selectedYear == null) return true;
        return date.year == selectedYear && date.month == selectedMonth;
      } else if (period == "Tahun Tertentu") {
        if (selectedYear == null) return true;
        return date.year == selectedYear;
      }
      return true; // "Semua Waktu" or unhandled
    }).toList();
  }

  static int calculateTotal(List<MaintenanceRecord> records) {
    return records.fold(0, (sum, item) => sum + item.cost);
  }

  static Map<String, int> groupByServiceType(List<MaintenanceRecord> records) {
    final groupedCosts = <String, int>{};
    for (var r in records) {
      final type = ServiceTypes.canonical(r.serviceType);
      groupedCosts[type] = (groupedCosts[type] ?? 0) + r.cost;
    }
    return groupedCosts;
  }
}
