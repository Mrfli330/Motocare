import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/data/database/database_helper.dart';
import 'package:motocare/data/models/user_model.dart';
import 'package:motocare/features/user/reminder/reminder_list_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const notifChannel = MethodChannel('dexterous.com/flutter/local_notifications');

  late int userId;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await DatabaseHelper.instance.closeDatabase();
    DatabaseHelper.setDatabaseFileNameForTest('motocare_reminder_delete_test.db');
    final db = await DatabaseHelper.instance.database;
    await db.delete('reminders');
    await db.delete('users');
    userId = await db.insert('users', {
      'full_name': 'Budi',
      'email': 'budi@example.com',
      'password_hash': 'x',
      'created_at': DateTime.now().toIso8601String(),
    });
    await db.insert('reminders', {
      'user_id': userId,
      'title': 'Ganti Oli Mesin',
      'description': 'Oli 10W-40',
      'target_date': '2026-12-25',
      'status': 'Akan Datang',
      'created_at': DateTime.now().toIso8601String(),
    });

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(notifChannel, (call) async {
      if (call.method == 'cancel') {
        throw PlatformException(
          code: 'error',
          message: 'Missing type parameter',
        );
      }
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(notifChannel, null);
  });

  tearDownAll(() async {
    await DatabaseHelper.instance.closeDatabase();
  });

  testWidgets(
    'hapus pengingat tetap sukses meski NotificationService lempar PlatformException',
    (tester) async {
      final user = UserModel(
        id: userId,
        fullName: 'Budi',
        email: 'budi@example.com',
        passwordHash: 'x',
        roles: const ['user'],
        createdAt: DateTime.now().toIso8601String(),
      );

      await tester.pumpWidget(
        MaterialApp(home: ReminderListScreen(user: user)),
      );
      await tester.pump(const Duration(milliseconds: 600));

      expect(find.text('Ganti Oli Mesin'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.delete).first);
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Hapus Pengingat'), findsOneWidget);
      await tester.tap(find.text('Hapus'));
      await tester.pump(const Duration(milliseconds: 600));

      expect(find.text('Pengingat berhasil dihapus!'), findsOneWidget);
      expect(find.text('Ganti Oli Mesin'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
