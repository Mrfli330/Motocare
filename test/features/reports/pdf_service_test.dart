import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/data/models/maintenance_record_model.dart';
import 'package:motocare/data/models/user_model.dart';
import 'package:motocare/features/reports/pdf_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  group('PdfService Unit Tests', () {
    final tUser = UserModel(
      id: 1,
      fullName: 'Test User',
      email: 'test@example.com',
      passwordHash: 'hashed_password_123',
      roles: ['user'],
      createdAt: '2026-01-01T00:00:00Z',
    );

    final tRecords = [
      MaintenanceRecord(
        id: 1,
        userId: 1,
        serviceType: 'Ganti Oli',
        title: 'Ganti Oli Mesin',
        serviceDate: '2026-01-10',
        odometer: 10000,
        cost: 150000,
        notes: 'Menggunakan oli sintetis Motul',
        createdAt: '2026-01-10T10:00:00Z',
        updatedAt: '2026-01-10T10:00:00Z',
      ),
      MaintenanceRecord(
        id: 2,
        userId: 1,
        serviceType: 'Servis Ringan',
        title: 'Pembersihan Karburator',
        serviceDate: '2026-02-15',
        odometer: 12000,
        cost: 75000,
        notes: 'Pembersihan rutin karburator dan filter udara',
        createdAt: '2026-02-15T11:00:00Z',
        updatedAt: '2026-02-15T11:00:00Z',
      ),
      MaintenanceRecord(
        id: 3,
        userId: 1,
        serviceType: 'Ganti Ban',
        title: 'Ganti Ban Belakang',
        serviceDate: '2026-03-20',
        odometer: 15000,
        cost: 300000,
        notes: 'Ban belakang Pirelli Diablo Rosso Sport',
        createdAt: '2026-03-20T12:00:00Z',
        updatedAt: '2026-03-20T12:00:00Z',
      ),
      MaintenanceRecord(
        id: 4,
        userId: 1,
        serviceType: 'Servis Berat',
        title: 'Overhaul Mesin',
        serviceDate: '2026-04-25',
        odometer: 20000,
        cost: 1000000,
        notes: 'Penggantian klep dan piston. Sekalian stel ulang',
        createdAt: '2026-04-25T13:00:00Z',
        updatedAt: '2026-04-25T13:00:00Z',
      ),
      MaintenanceRecord(
        id: 5,
        userId: 1,
        serviceType: 'Lainnya',
        title: 'Cuci Motor',
        serviceDate: '2026-05-01',
        odometer: 20100,
        cost: 20000,
        notes: 'Cuci motor detailing',
        createdAt: '2026-05-01T14:00:00Z',
        updatedAt: '2026-05-01T14:00:00Z',
      ),
      MaintenanceRecord(
        id: 6,
        userId: 1,
        serviceType: 'Ganti Oli',
        title: 'Ganti Oli Transmisi',
        serviceDate: '2026-05-15',
        odometer: 21000,
        cost: 100000,
        notes: 'Penggantian oli transmisi matic, rutin',
        createdAt: '2026-05-15T15:00:00Z',
        updatedAt: '2026-05-15T15:00:00Z',
      ),
      MaintenanceRecord(
        id: 7,
        userId: 1,
        serviceType: 'Ganti Ban',
        title: 'Ganti Ban Depan',
        serviceDate: '2026-06-01',
        odometer: 22000,
        cost: 250000,
        notes: 'Ban depan Michelin Pilot Street',
        createdAt: '2026-06-01T16:00:00Z',
        updatedAt: '2026-06-01T16:00:00Z',
      ),
      MaintenanceRecord(
        id: 8,
        userId: 1,
        serviceType: 'Servis Ringan',
        title: 'Pengecekan Busi',
        serviceDate: '2026-06-10',
        odometer: 22500,
        cost: 25000,
        notes: 'Pembersihan dan pengecekan celah busi',
        createdAt: '2026-06-10T17:00:00Z',
        updatedAt: '2026-06-10T17:00:00Z',
      ),
      MaintenanceRecord(
        id: 9,
        userId: 1,
        serviceType: 'Lainnya',
        title: 'Perbaikan Lampu Sein',
        serviceDate: '2026-07-01',
        odometer: 23000,
        cost: 35000,
        notes: 'Ganti bohlam lampu sein kiri depan',
        createdAt: '2026-07-01T18:00:00Z',
        updatedAt: '2026-07-01T18:00:00Z',
      ),
      MaintenanceRecord(
        id: 10,
        userId: 1,
        serviceType: 'Ganti Oli',
        title: 'Ganti Oli Gardan',
        serviceDate: '2026-07-15',
        odometer: 23500,
        cost: 60000,
        notes: 'Rutin ganti oli gardan',
        createdAt: '2026-07-15T19:00:00Z',
        updatedAt: '2026-07-15T19:00:00Z',
      ),
    ];

    final pdfService = PdfService();

    // Helper to verify PDF is valid by checking PDF header and footer
    bool isValidPdf(Uint8List bytes) {
      if (bytes.length < 10) return false;
      final header = String.fromCharCodes(bytes.sublist(0, 5));
      if (header != '%PDF-') return false;
      final footer = String.fromCharCodes(bytes.sublist(bytes.length - 9));
      return footer.contains('%%EOF');
    }

    test(
      'generateServiceHistoryReport - empty records generates PDF',
      () async {
        final bytes = await pdfService.generateServiceHistoryReport(
          user: tUser,
          records: [],
        );
        expect(isValidPdf(bytes), isTrue);
        expect(bytes.length, greaterThan(0));
      },
    );

    test(
      'generateServiceHistoryReport - single record generates PDF',
      () async {
        final singleRecord = [tRecords.first];
        final bytes = await pdfService.generateServiceHistoryReport(
          user: tUser,
          records: singleRecord,
          vehicleName: 'Motor Test',
          licensePlate: 'D 1234 XY',
        );
        expect(isValidPdf(bytes), isTrue);
        expect(bytes.length, greaterThan(0));
      },
    );

    test(
      'generateServiceHistoryReport - multiple records generates larger PDF',
      () async {
        final bytes = await pdfService.generateServiceHistoryReport(
          user: tUser,
          records: tRecords,
          vehicleName: 'Motor Test',
          licensePlate: 'D 1234 XY',
        );
        expect(isValidPdf(bytes), isTrue);
        // Multiple records should produce larger file than empty
        final emptyBytes = await pdfService.generateServiceHistoryReport(
          user: tUser,
          records: [],
        );
        expect(bytes.length, greaterThan(emptyBytes.length));
      },
    );

    test('generateServiceHistoryReport - date filtering works', () async {
      final startDate = DateTime(2026, 3, 1);
      final endDate = DateTime(2026, 5, 31);
      final bytes = await pdfService.generateServiceHistoryReport(
        user: tUser,
        records: tRecords,
        startDate: startDate,
        endDate: endDate,
      );
      expect(isValidPdf(bytes), isTrue);
      expect(bytes.length, greaterThan(0));
    });

    test('generateExpenseReport - empty records generates PDF', () async {
      final bytes = await pdfService.generateExpenseReport(
        user: tUser,
        records: [],
      );
      expect(isValidPdf(bytes), isTrue);
      expect(bytes.length, greaterThan(0));
    });

    test('generateExpenseReport - single record generates PDF', () async {
      final singleRecord = [tRecords.first];
      final bytes = await pdfService.generateExpenseReport(
        user: tUser,
        records: singleRecord,
        vehicleName: 'Motor Test',
        licensePlate: 'D 1234 XY',
      );
      expect(isValidPdf(bytes), isTrue);
      expect(bytes.length, greaterThan(0));
    });

    test(
      'generateExpenseReport - multiple records generates larger PDF',
      () async {
        final bytes = await pdfService.generateExpenseReport(
          user: tUser,
          records: tRecords,
          vehicleName: 'Motor Test',
          licensePlate: 'D 1234 XY',
        );
        expect(isValidPdf(bytes), isTrue);
        final emptyBytes = await pdfService.generateExpenseReport(
          user: tUser,
          records: [],
        );
        expect(bytes.length, greaterThan(emptyBytes.length));
      },
    );

    test('generateExpenseReport - date filtering works', () async {
      final startDate = DateTime(2026, 6, 1);
      final endDate = DateTime(2026, 7, 31);
      final bytes = await pdfService.generateExpenseReport(
        user: tUser,
        records: tRecords,
        startDate: startDate,
        endDate: endDate,
      );
      expect(isValidPdf(bytes), isTrue);
      expect(bytes.length, greaterThan(0));
    });

    test('generateServiceHistoryReport - unicode/special characters in notes', () async {
      // Simulasi catatan dengan karakter aksen, simbol, dan emoji.
      final unicodeRecord = MaintenanceRecord(
        id: 100,
        userId: 1,
        serviceType: 'Ganti Oli',
        title: 'Ganti Oli — Pembersihïng',
        serviceDate: '2026-08-01',
        odometer: 24000,
        cost: 200000,
        notes:
            'Oli Motûl 5W-30, sêlahsêruh kâlîs 15% — total ñilaî 170.000 💰 ✅',
        createdAt: '2026-08-01T10:00:00Z',
        updatedAt: '2026-08-01T10:00:00Z',
      );
      final bytes = await pdfService.generateServiceHistoryReport(
        user: tUser,
        records: [unicodeRecord],
        vehicleName: 'Kendaraan — Uji Ünïcode',
        licensePlate: 'D 1234 XY',
      );
      expect(isValidPdf(bytes), isTrue);
      expect(bytes.length, greaterThan(100));
    });

    test(
      'generateExpenseReport - unicode/special characters in notes',
      () async {
        final unicodeRecord = MaintenanceRecord(
          id: 200,
          userId: 1,
          serviceType: 'Servis Berat',
          title: 'Overhaul — Rêstorasi',
          serviceDate: '2026-09-01',
          odometer: 25000,
          cost: 1500000,
          notes: 'Pérgantîan kâpitâl, sêkalian sêtêl ulang ⚠️ 🛠️',
          createdAt: '2026-09-01T10:00:00Z',
          updatedAt: '2026-09-01T10:00:00Z',
        );
        final bytes = await pdfService.generateExpenseReport(
          user: tUser,
          records: [unicodeRecord],
          vehicleName: 'Motor Ünïcode Têst',
          licensePlate: 'D 9999 ZK',
        );
        expect(isValidPdf(bytes), isTrue);
        expect(bytes.length, greaterThan(100));
      },
    );
  });
}
