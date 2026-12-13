import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:motocare/data/database/database_helper.dart';
import 'package:motocare/data/models/user_model.dart';
import 'package:motocare/features/user/maintenance/service_history_screen.dart';

/// Widget test untuk interaksi Riwayat Perawatan:
/// 1. Kartu punya ikon edit + hapus, dan klik kartu -> halaman Detail Servis.
/// 2. Ikon hapus -> dialog konfirmasi; Batal tidak menghapus data.
/// 3. Konfirmasi hapus -> record terhapus dari SQLite dan daftar diperbarui.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  late int userId;
  late int recordId;

  UserModel user() => UserModel(
    id: userId,
    fullName: 'Budi',
    email: 'budi@example.com',
    passwordHash: 'x',
    roles: ['user'],
    createdAt: DateTime.now().toIso8601String(),
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await DatabaseHelper.instance.closeDatabase();
    DatabaseHelper.setDatabaseFileNameForTest(
      'motocare_service_history_test.db',
    );
    final db = await DatabaseHelper.instance.database;
    await db.delete('maintenance_records');
    await db.delete('users');
    userId = await db.insert('users', {
      'full_name': 'Budi',
      'email': 'budi@example.com',
      'password_hash': 'x',
      'created_at': DateTime.now().toIso8601String(),
    });
    recordId = await db.insert('maintenance_records', {
      'user_id': userId,
      'service_type': 'Ganti Oli',
      'service_date': DateTime.now().toIso8601String(),
      'odometer': 12000,
      'cost': 90000,
      'notes': 'Oli synthetic',
      'created_at': DateTime.now().toIso8601String(),
    });
  });

  tearDownAll(() async {
    await DatabaseHelper.instance.closeDatabase();
  });

  testWidgets(
    '1. Kartu riwayat punya ikon edit + hapus; klik kartu -> Detail Servis',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(home: ServiceHistoryScreen(user: user())),
      );
      await tester.pump(const Duration(milliseconds: 600));

      expect(find.text('Riwayat Perawatan'), findsOneWidget);
      expect(find.text('Ganti Oli'), findsOneWidget);
      expect(find.byIcon(Icons.edit), findsOneWidget);
      expect(find.byIcon(Icons.delete_outline), findsOneWidget);

      // Klik kartu -> halaman detail (read-only), bukan form edit
      await tester.tap(find.text('Ganti Oli'));
      await tester.pumpAndSettle();

      expect(find.text('Detail Servis'), findsOneWidget);
      expect(find.text('Edit Catatan'), findsOneWidget);
      expect(find.text('Hapus Catatan'), findsOneWidget);
      // Form edit TIDAK boleh terbuka otomatis
      expect(find.text('Simpan Catatan'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    '2. Ikon hapus -> dialog konfirmasi; Batal tidak menghapus data',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(home: ServiceHistoryScreen(user: user())),
      );
      await tester.pump(const Duration(milliseconds: 600));

      await tester.tap(find.byIcon(Icons.delete_outline));
      await tester.pumpAndSettle();
      expect(find.text('Hapus Catatan'), findsOneWidget);

      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();

      // Record masih ada
      final db = await DatabaseHelper.instance.database;
      final rows = await db.query(
        'maintenance_records',
        where: 'id = ?',
        whereArgs: [recordId],
      );
      expect(rows, isNotEmpty);
      expect(find.text('Ganti Oli'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    '3. Ikon edit -> form edit terbuka; tombol Edit di detail -> form edit terbuka',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(home: ServiceHistoryScreen(user: user())),
      );
      await tester.pump(const Duration(milliseconds: 600));

      // Ikon edit di kartu -> form edit
      await tester.tap(find.byIcon(Icons.edit));
      await tester.pumpAndSettle();
      expect(find.text('Edit Catatan Servis'), findsOneWidget);
      expect(find.text('Perbarui Catatan'), findsOneWidget);

      // Kembali ke daftar tanpa menyimpan
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Riwayat Perawatan'), findsOneWidget);

      // Kartu -> detail, tombol "Edit Catatan" -> form edit
      await tester.tap(find.text('Ganti Oli'));
      await tester.pumpAndSettle();
      expect(find.text('Detail Servis'), findsOneWidget);

      await tester.tap(find.text('Edit Catatan'));
      await tester.pumpAndSettle();
      expect(find.text('Edit Catatan Servis'), findsOneWidget);
      expect(find.text('Perbarui Catatan'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    '4. Konfirmasi hapus -> data terhapus dari SQLite & daftar diperbarui',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(home: ServiceHistoryScreen(user: user())),
      );
      await tester.pump(const Duration(milliseconds: 600));

      await tester.tap(find.byIcon(Icons.delete_outline));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Hapus'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      final db = await DatabaseHelper.instance.database;
      final rows = await db.query(
        'maintenance_records',
        where: 'id = ?',
        whereArgs: [recordId],
      );
      expect(rows, isEmpty);

      expect(find.text('Ganti Oli'), findsNothing);
      expect(find.text('Tidak ada riwayat ditemukan.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
