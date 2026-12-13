import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/data/models/maintenance_record_model.dart';
import 'package:motocare/data/models/user_model.dart';
import 'package:motocare/features/reports/report_options_screen.dart';
import 'package:motocare/features/reports/report_viewer_screen.dart';

/// Test widget untuk dropdown format ekspor & perilaku tombol Simpan/Bagikan
/// yang mengikuti format terpilih.
void main() {
  group('ReportViewerScreen Export Format UI', () {
    late UserModel testUser;
    late List<MaintenanceRecord> testRecords;

    setUp(() {
      testUser = UserModel(
        id: 1,
        fullName: 'Test User',
        email: 'test@example.com',
        passwordHash: 'dummy',
        roles: ['user'],
        createdAt: '2026-01-01',
      );
      testRecords = [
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
    });

    Widget buildViewer() {
      return MaterialApp(
        home: ReportViewerScreen(
          user: testUser,
          records: testRecords,
          reportType: ReportType.serviceHistory,
          vehicleName: 'Honda Beat',
          licensePlate: 'B 1234 XYZ',
          startDate: DateTime(2026, 1, 1),
          endDate: DateTime(2026, 12, 31),
        ),
      );
    }

    testWidgets(
      'dropdown tersedia & kontrol orientasi tampil hanya saat PDF dipilih',
      (tester) async {
        await tester.pumpWidget(buildViewer());
        // Tunggu frame stabil setelah initState & post-frame PDF gen.
        // Batasi durasi agar tidak hang saat PdfPreview memuat.
        await tester.pump(const Duration(seconds: 2));

        // Dropdown format tampil
        final dropdownFinder = find.byType(
          DropdownButtonFormField<ExportFormat>,
        );
        expect(dropdownFinder, findsOneWidget);

        // Default format PDF: kontrol orientasi terlihat
        expect(find.text('Portrait'), findsWidgets);
        expect(find.text('Landscape'), findsWidgets);

        // Label footer default PDF
        expect(find.text('Simpan PDF'), findsOneWidget);
        expect(find.text('Bagikan PDF'), findsOneWidget);

        // Ubah ke DOCX
        final dropdown = tester.widget<DropdownButtonFormField<ExportFormat>>(
          dropdownFinder,
        );
        dropdown.onChanged?.call(ExportFormat.docx);
        await tester.pump(const Duration(seconds: 1));

        // Saat DOCX: kontrol orientasi hilang
        expect(find.text('Portrait'), findsNothing);
        expect(find.text('Landscape'), findsNothing);

        // Label footer DOCX
        expect(find.text('Simpan Word (DOCX)'), findsOneWidget);
        expect(find.text('Bagikan Word (DOCX)'), findsOneWidget);
      },
    );

    testWidgets('pilih XLSX — kontrol orientasi tersembunyi & label benar', (
      tester,
    ) async {
      await tester.pumpWidget(buildViewer());
      await tester.pump(const Duration(seconds: 1));

      final dropdownFinder = find.byType(DropdownButtonFormField<ExportFormat>);
      final dropdown = tester.widget<DropdownButtonFormField<ExportFormat>>(
        dropdownFinder,
      );
      dropdown.onChanged?.call(ExportFormat.xlsx);
      await tester.pump(const Duration(seconds: 1));

      // Orientasi control hilang
      expect(find.text('Portrait'), findsNothing);
      expect(find.text('Landscape'), findsNothing);

      // Label footer XLSX
      expect(find.text('Simpan Excel (XLSX)'), findsOneWidget);
      expect(find.text('Bagikan Excel (XLSX)'), findsOneWidget);
    });

    testWidgets('kembali ke PDF — kontrol orientasi muncul lagi', (
      tester,
    ) async {
      await tester.pumpWidget(buildViewer());
      await tester.pump(const Duration(seconds: 1));

      final dropdownFinder = find.byType(DropdownButtonFormField<ExportFormat>);
      final dropdown = tester.widget<DropdownButtonFormField<ExportFormat>>(
        dropdownFinder,
      );
      dropdown.onChanged?.call(ExportFormat.docx);
      await tester.pump(const Duration(seconds: 1));
      dropdown.onChanged?.call(ExportFormat.pdf);
      await tester.pump(const Duration(seconds: 1));

      // Kembali ke PDF: orientasi tampil lagi
      expect(find.text('Portrait'), findsWidgets);
      expect(find.text('Landscape'), findsWidgets);

      // Label footer kembali ke PDF
      expect(find.text('Simpan PDF'), findsOneWidget);
      expect(find.text('Bagikan PDF'), findsOneWidget);
    });
  });
}
