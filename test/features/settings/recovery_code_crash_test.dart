import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/features/settings/recovery_code_screen.dart';
import 'package:motocare/data/models/user_model.dart';
import 'package:motocare/data/database/database_helper.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:bcrypt/bcrypt.dart';

/// Regression test untuk crash Recovery Code (_dependents.isEmpty is not true).
/// Reproduksi: buka RecoveryCodeScreen -> klik "Buat Recovery Code Baru" ->
/// masukkan password -> klik "Lanjut" (Navigator.pop dialog).
void main() {
  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  late int userId;
  const password = 'password123';

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await DatabaseHelper.instance.closeDatabase();
    DatabaseHelper.setDatabaseFileNameForTest('recovery_code_crash_test.db');
    // Inisialisasi database SEBELUM masuk fake-async zone testWidgets
    // (file I/O SQLite asinkron tidak terselesaikan oleh pumpAndSettle).
    final db = await DatabaseHelper.instance.database;
    await db.delete('users');
    final id = await db.insert('users', {
      'full_name': 'Test User',
      'email': 'test@example.com',
      'password_hash': BCrypt.hashpw(password, BCrypt.gensalt()),
      'roles': 'user',
      'created_at': DateTime.now().toIso8601String(),
    });
    userId = id;
  });

  tearDownAll(() async {
    await DatabaseHelper.instance.closeDatabase();
  });

  testWidgets(
    'Regression: RecoveryCodeScreen tidak crash saat buat recovery code via dialog',
    (WidgetTester tester) async {
      final user = UserModel(
        id: userId,
        fullName: 'Test User',
        email: 'test@example.com',
        passwordHash: 'dummy',
        roles: ['user'],
        createdAt: DateTime.now().toIso8601String(),
      );

      await tester.pumpWidget(
        MaterialApp(home: RecoveryCodeScreen(user: user)),
      );

      // Tunggu loading status selesai (_loading=false)
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Cari dan klik tombol pembuatan recovery code baru
      final btn = find.text('Buat Recovery Code Baru');
      expect(btn, findsOneWidget);
      await tester.tap(btn);
      await tester.pump(const Duration(milliseconds: 300));

      // Dialog verifikasi password harus muncul
      expect(find.text('Verifikasi Password'), findsOneWidget);

      // Masukkan password dan klik Lanjut (ini memicu Navigator.pop dialog)
      await tester.enterText(find.byType(TextFormField), password);
      await tester.pump();

      await tester.tap(find.text('Lanjut'));
      // Pump beberapa frame untuk melewati animasi dialog keluar + setState
      // di parent _startRotate() (yang dulu memicu crash _dependents.isEmpty).
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 500));

      // Tidak ada exception widget/rendering selama seluruh flow dialog.
      expect(tester.takeException(), isNull);
    },
  );
}
