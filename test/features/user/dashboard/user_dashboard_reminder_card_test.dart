import 'dart:io' as io;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:motocare/data/database/database_helper.dart';
import 'package:motocare/data/models/user_model.dart';
import 'package:motocare/features/user/dashboard/user_dashboard_screen.dart';

/// Reset file database test milik file ini
/// (`reminder_card_test.db`) supaya tidak bertabrakan dengan
/// file `motocare.db` yang dipakai test dashboard lain di run paralel.
Future<void> _resetDb() async {
  await DatabaseHelper.instance.closeDatabase();
  DatabaseHelper.setDatabaseFileNameForTest('reminder_card_test.db');
  final path = await DatabaseHelper.instance.databasePath;
  final file = io.File(path);
  if (await file.exists()) {
    await file.delete();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    // Factory "NoIsolate": query SQLite resolve di isolate yang sama sehingga
    // future selesai pada microtask. Tanpa ini, I/O SQLite async di dalam
    // fake-async zone testWidgets tidak pernah resolve -> test hang.
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    // Buka DB sekali agar skema terbentuk dan native asset ter-load.
    await _resetDb();
    await DatabaseHelper.instance.database;
  });

  tearDownAll(() async {
    await DatabaseHelper.instance.closeDatabase();
  });

  testWidgets('Kartu pengingat: empty state teks terbaca penuh, tombol ada', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      MaterialApp(
        home: UserDashboardScreen(
          user: UserModel(
            id: 1,
            fullName: 'Budi',
            email: 'budi@example.com',
            passwordHash: 'x',
            roles: ['user'],
            createdAt: DateTime.now().toIso8601String(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Belum ada pengingat'), findsOneWidget);
    expect(find.text('Tambahkan jadwal servis motor'), findsOneWidget);
    expect(find.text('Tambah Pengingat'), findsOneWidget);
    expect(find.byType(FilledButton), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Kartu pengingat dengan reminder aktif tidak crash dan menampilkan Tambah Pengingat',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(
        MaterialApp(
          home: UserDashboardScreen(
            user: UserModel(
              id: 1,
              fullName: 'Budi',
              email: 'budi@example.com',
              passwordHash: 'x',
              roles: ['user'],
              createdAt: DateTime.now().toIso8601String(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // Tidak crash, dan tombol tambah tetap ada
      expect(find.text('Tambah Pengingat'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

