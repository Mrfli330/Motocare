import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/data/models/maintenance_record_model.dart';
import 'package:motocare/data/models/user_model.dart';
import 'package:motocare/features/reports/excel_service.dart';
import 'package:motocare/features/reports/word_service.dart';

void main() {
  group('WordService & ExcelService Tests', () {
    final user = UserModel(
      id: 1,
      fullName: 'Test User',
      email: 'test@example.com',
      passwordHash: 'dummy',
      roles: ['user'],
      createdAt: '2026-01-01',
    );
    final records = [
      MaintenanceRecord(
        id: 1,
        userId: 1,
        serviceDate: '2026-05-01',
        serviceType: 'Ganti Oli',
        cost: 50000,
        odometer: 10000,
        notes: 'Oli mesin',
      ),
    ];

    test(
      'ExcelService generates service history & expense report successfully',
      () {
        final excelService = ExcelService();

        final historyBytes = excelService.generateServiceHistoryReport(
          user: user,
          records: records,
          vehicleName: 'Honda Beat',
          licensePlate: 'B 1234 XYZ',
        );
        expect(historyBytes, isNotEmpty);

        final expenseBytes = excelService.generateExpenseReport(
          user: user,
          records: records,
          vehicleName: 'Honda Beat',
          licensePlate: 'B 1234 XYZ',
        );
        expect(expenseBytes, isNotEmpty);
      },
    );

    test('WordService generates service history & expense report successfully when template exists', () async {
      final file = File('assets/report_template.docx');
      if (!file.existsSync()) {
        // Skip test if template missing
        return;
      }
      final templateBytes = file.readAsBytesSync();
      final wordService = WordService(templateBytes);

      final historyBytes = await wordService.generateServiceHistoryReport(
        user: user,
        records: records,
        vehicleName: 'Honda Beat',
        licensePlate: 'B 1234 XYZ',
      );
      expect(historyBytes, isNotNull);

      final expenseBytes = await wordService.generateExpenseReport(
        user: user,
        records: records,
        vehicleName: 'Honda Beat',
        licensePlate: 'B 1234 XYZ',
      );
      expect(expenseBytes, isNotNull);
    });
  });
}
