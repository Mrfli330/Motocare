import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/data/models/maintenance_record_model.dart';
import 'package:motocare/logic/maintenance_calculator.dart';

void main() {
  group('MaintenanceCalculator Unit Tests', () {
    final sampleRecords = [
      const MaintenanceRecord(
        id: 1,
        userId: 1,
        serviceType: 'Ganti Oli',
        serviceDate: '2026-01-10',
        odometer: 1000,
        cost: 100000,
      ),
      const MaintenanceRecord(
        id: 2,
        userId: 1,
        serviceType: 'Oil Change', // Legacy alias
        serviceDate: '2026-01-20',
        odometer: 1200,
        cost: 150000,
      ),
      const MaintenanceRecord(
        id: 3,
        userId: 1,
        serviceType: 'Servis Rem',
        serviceDate: '2026-02-15',
        odometer: 1500,
        cost: 200000,
      ),
      const MaintenanceRecord(
        id: 4,
        userId: 1,
        serviceType: 'Inspeksi Umum',
        serviceDate: '2026-03-01',
        odometer: 1800,
        cost: 50000,
      ),
      const MaintenanceRecord(
        id: 5,
        userId: 1,
        serviceType: 'Lainnya',
        serviceDate: '2026-03-05',
        odometer: 1900,
        cost: 0, // Zero-cost handling test case
      ),
    ];

    test('calculateTotal sums up all costs accurately (Jan: 250k, Feb: 200k, Mar: 50k -> Total: 500k)', () {
      final total = MaintenanceCalculator.calculateTotal(sampleRecords);
      expect(total, 500000);
    });

    test('filterByPeriod - Semua Waktu returns all records', () {
      final filtered = MaintenanceCalculator.filterByPeriod(
        sampleRecords,
        'Semua Waktu',
      );
      expect(filtered.length, 5);
      expect(MaintenanceCalculator.calculateTotal(filtered), 500000);
    });

    test(
      'filterByPeriod - Bulan Ini returns records for current month only',
      () {
        // Mock reference date as 2026-01-15
        final refDate = DateTime(2026, 1, 15);
        final filtered = MaintenanceCalculator.filterByPeriod(
          sampleRecords,
          'Bulan Ini',
          referenceDate: refDate,
        );
        expect(filtered.length, 2);
        expect(MaintenanceCalculator.calculateTotal(filtered), 250000);
      },
    );

    test('filterByPeriod - Tahun Ini returns records for specified year', () {
      // Mock reference date as 2026-11-07
      final refDate = DateTime(2026, 11, 7);
      final filtered = MaintenanceCalculator.filterByPeriod(
        sampleRecords,
        'Tahun Ini',
        referenceDate: refDate,
      );
      expect(filtered.length, 5);
      expect(MaintenanceCalculator.calculateTotal(filtered), 500000);
    });

    test('filterByPeriod - Tanggal Tertentu filters by exact date', () {
      final refDate = DateTime(2026, 1, 20);
      final filtered = MaintenanceCalculator.filterByPeriod(
        sampleRecords,
        'Tanggal Tertentu',
        referenceDate: refDate,
        selectedDate: DateTime(2026, 1, 20),
      );
      expect(filtered.length, 1);
      expect(filtered.first.cost, 150000);
    });

    test('filterByPeriod - Bulan Tertentu filters by month and year', () {
      final filtered = MaintenanceCalculator.filterByPeriod(
        sampleRecords,
        'Bulan Tertentu',
        referenceDate: DateTime(2026, 1, 15),
        selectedMonth: 2,
        selectedYear: 2026,
      );
      expect(filtered.length, 1);
      expect(filtered.first.cost, 200000);
    });

    test('filterByPeriod - Tahun Tertentu filters by year', () {
      final filtered = MaintenanceCalculator.filterByPeriod(
        sampleRecords,
        'Tahun Tertentu',
        referenceDate: DateTime(2026, 1, 15),
        selectedYear: 2025,
      );
      expect(filtered.length, 0);
    });

    test('filterByPeriod - period without data returns empty list', () {
      final filtered = MaintenanceCalculator.filterByPeriod(
        sampleRecords,
        'Bulan Tertentu',
        referenceDate: DateTime(2026, 1, 15),
        selectedMonth: 12,
        selectedYear: 2026,
      );
      expect(filtered.length, 0);
    });

    test('filterByPeriod - total recalculates after filter changes', () {
      final janRecords = MaintenanceCalculator.filterByPeriod(
        sampleRecords,
        'Bulan Tertentu',
        referenceDate: DateTime(2026, 1, 15),
        selectedMonth: 1,
        selectedYear: 2026,
      );
      expect(MaintenanceCalculator.calculateTotal(janRecords), 250000);

      final febRecords = MaintenanceCalculator.filterByPeriod(
        sampleRecords,
        'Bulan Tertentu',
        referenceDate: DateTime(2026, 1, 15),
        selectedMonth: 2,
        selectedYear: 2026,
      );
      expect(MaintenanceCalculator.calculateTotal(febRecords), 200000);
    });

    test('groupByServiceType canonicalizes service names and aggregates costs correctly', () {
      final grouped = MaintenanceCalculator.groupByServiceType(sampleRecords);

      // 'Ganti Oli' and legacy alias 'Oil Change' should be merged into canonical 'Ganti Oli'
      expect(grouped['Ganti Oli'], 250000);
      expect(grouped['Servis Rem'], 200000);
      expect(grouped['Inspeksi Umum'], 50000);
      expect(grouped['Lainnya'], 0);
    });

    test('Zero-cost handling is accounted for without errors', () {
      final zeroRecords = [
        const MaintenanceRecord(
          id: 10,
          userId: 1,
          serviceType: 'Lainnya',
          serviceDate: '2026-01-01',
          odometer: 100,
          cost: 0,
        ),
      ];
      expect(MaintenanceCalculator.calculateTotal(zeroRecords), 0);
      final grouped = MaintenanceCalculator.groupByServiceType(zeroRecords);
      expect(grouped['Lainnya'], 0);
    });
  });
}
