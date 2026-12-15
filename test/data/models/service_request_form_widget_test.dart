import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/features/user/service_request/service_request_form_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('ServiceRequestFormScreen menampilkan field lengkap', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: ServiceRequestFormScreen(
          userId: 'user-1',
          workshopId: 'workshop-1',
          requestNumber: 'REQ-20261208-001',
        ),
      ),
    );
    // Tunggu _loadMotorcycles selesai (offline -> kosong).
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Buat Laporan Kerusakan'), findsOneWidget);
    expect(find.text('Kendaraan'), findsOneWidget);
    expect(find.text('Judul Kerusakan'), findsOneWidget);
    expect(find.text('Deskripsi'), findsOneWidget);
    expect(find.text('Foto Kondisi Motor (Opsional)'), findsOneWidget);
    expect(find.text('Kamera'), findsOneWidget);
    expect(find.text('Galeri'), findsOneWidget);
    expect(find.text('Kirim Laporan'), findsOneWidget);
  });

  testWidgets('ServiceRequestFormScreen validasi judul kosong menampilkan error',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: ServiceRequestFormScreen(
          userId: 'user-1',
          workshopId: 'workshop-1',
          requestNumber: 'REQ-20261208-001',
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    await tester.tap(find.text('Kirim Laporan'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Judul wajib diisi'), findsOneWidget);
  });
}
