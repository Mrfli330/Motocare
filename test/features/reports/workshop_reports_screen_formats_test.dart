import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/data/database/database_helper.dart';
import 'package:motocare/data/models/user_model.dart';
import 'package:motocare/features/owner/dashboard/workshop_reports_screen.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Regression test untuk tombol Buat/Pratinjau pada halaman Laporan Bengkel.
///
/// Memastikan label dan ikon tombol utama mengikuti format yang dipilih,
/// dan pergantian format tidak meninggalkan label format lama.
void main() {
  const dbFile = 'motocare_workshop_fmt_test.db';

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await DatabaseHelper.instance.close();
    DatabaseHelper.setDatabaseFileNameForTest(dbFile);
    final p = '.dart_tool/sqflite_common_ffi/databases/$dbFile';
    if (File(p).existsSync()) File(p).deleteSync();
    final db = await DatabaseHelper.instance.database;
    await db.delete('stock_transactions');
    await db.delete('inventory');
    await db.delete('users');
    await db.insert('users', {
      'id': 1,
      'full_name': 'Owner Test',
      'email': 'owner-test@example.com',
      'password_hash': 'x',
      'roles': 'owner',
      'created_at': '2024-01-01T00:00:00',
    });
    await db.insert('inventory', {
      'owner_id': 1,
      'item_name': 'Oli Mesin',
      'item_code': 'OLI-01',
      'category': 'Oli',
      'stock': 10,
      'minimum_stock': 2,
      'buying_price': 10000,
      'selling_price': 15000,
      'is_archived': 0,
      'created_at': '2024-01-01T00:00:00',
      'updated_at': '2024-01-01T00:00:00',
    });
  });

  tearDownAll(() async {
    await DatabaseHelper.instance.close();
    final p = '.dart_tool/sqflite_common_ffi/databases/$dbFile';
    if (File(p).existsSync()) File(p).deleteSync();
  });

  Future<void> loadScreen(WidgetTester tester) async {
    // sqflite_common_ffi menjalankan query di isolate -> butuh event loop nyata.
    await tester.runAsync(() async {
      await tester.pumpWidget(
        MaterialApp(
          home: WorkshopReportsScreen(
            owner: UserModel(
              id: 1,
              fullName: 'Owner Test',
              email: 'owner-test@example.com',
              passwordHash: 'x',
              roles: const ['owner'],
              createdAt: '2024-01-01',
            ),
          ),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 800));
    });
    await tester.pump();
    final err = tester.takeException();
    if (err != null) throw err;
  }

  testWidgets('default: Buat PDF & Pratinjau PDF', (tester) async {
    await loadScreen(tester);

    expect(find.text('Buat PDF'), findsOneWidget);
    expect(find.text('Pratinjau PDF'), findsOneWidget);
  });

  testWidgets('pilih Excel: label Buat/Pratinjau jadi Excel', (tester) async {
    await loadScreen(tester);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Excel'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Buat Excel'), findsOneWidget);
    expect(find.text('Pratinjau Excel'), findsOneWidget);
    expect(find.text('Buat PDF'), findsNothing);
    expect(find.text('Pratinjau PDF'), findsNothing);
  });

  testWidgets('pindah PDF -> Word -> Excel -> PDF', (tester) async {
    await loadScreen(tester);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Word'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Buat Word'), findsOneWidget);
    expect(find.text('Pratinjau Word'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Excel'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Buat Excel'), findsOneWidget);
    expect(find.text('Pratinjau Excel'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'PDF'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Buat PDF'), findsOneWidget);
    expect(find.text('Pratinjau PDF'), findsOneWidget);
  });

  testWidgets('ikon tombol utama ikut format', (tester) async {
    await loadScreen(tester);

    IconData mainIcon(String label) {
      return tester
          .widget<Icon>(
            find.descendant(
              of: find.ancestor(
                of: find.text(label),
                matching: find.byType(ElevatedButton),
              ),
              matching: find.byType(Icon),
            ),
          )
          .icon!;
    }

    expect(mainIcon('Buat PDF'), Icons.picture_as_pdf);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Word'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(mainIcon('Buat Word'), Icons.description);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Excel'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(mainIcon('Buat Excel'), Icons.table_chart);
  });
}
