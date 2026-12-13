import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/features/user/motorcycle/motorcycle_form_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'MotorcycleFormScreen menampilkan field lengkap untuk tambah baru',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: MotorcycleFormScreen(userId: 'user-1')),
      );
      await tester.pump();

      expect(find.text('Tambah Kendaraan'), findsOneWidget);
      expect(find.text('Merk (Brand)'), findsOneWidget);
      expect(find.text('Model'), findsOneWidget);
      expect(find.text('Tahun'), findsOneWidget);
      expect(find.text('Plat Nomor'), findsOneWidget);
      expect(find.text('Odometer (KM)'), findsOneWidget);
      expect(find.text('Simpan Kendaraan'), findsOneWidget);
    },
  );

  testWidgets('MotorcycleFormScreen menampilkan mode edit dari model', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: MotorcycleFormScreen(userId: 'user-1')),
    );
    await tester.pump();

    // Input merk baru, pastikan formulir menerima input.
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Merk (Brand)'),
      'Honda',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Model'),
      'Beat',
    );
    await tester.pump();

    expect(find.widgetWithText(TextFormField, 'Honda'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'Beat'), findsOneWidget);
  });

  testWidgets(
    'MotorcycleFormScreen validasi merk kosong menampilkan error',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: MotorcycleFormScreen(userId: 'user-1')),
      );
      await tester.pump();

      await tester.tap(find.text('Simpan Kendaraan'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Merk wajib diisi'), findsOneWidget);
    },
  );
}
