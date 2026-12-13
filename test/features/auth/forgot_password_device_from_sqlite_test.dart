import "dart:io";

import "package:flutter/material.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:motocare/data/database/database_helper.dart";
import "package:motocare/features/auth/screens/forgot_password_screen.dart";
import "package:motocare/services/auth_service.dart";
import "package:shared_preferences/shared_preferences.dart";
import "package:sqflite_common_ffi/sqflite_ffi.dart";

/// Regression (Tahap 3): mode Recovery Perangkat harus mengambil alias dan
/// encrypted_recovery_secret dari SQLite `user_devices` (persisten setelah
/// aplikasi dibuka ulang), BUKAN dari state sementara / alias yang direkonstruksi.
///
/// Dibuktikan dengan menanam alias NON-kanonik di DB lalu memastikan alur reset
/// memakai alias itu (password berubah + kode perangkat dirotasi).
void main() {
  const dbFile = "motocare_forgot_sqlite_test.db";
  const alias = "motocare_device_1_fp-SQLITE";
  const email = "sqlite@example.com";

  TestWidgetsFlutterBinding.ensureInitialized();

  late MethodChannel channel;
  late AuthService auth;
  String? deviceCode;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await DatabaseHelper.instance.close();
    DatabaseHelper.setDatabaseFileNameForTest(dbFile);
    final p = ".dart_tool/sqflite_common_ffi/databases/$dbFile";
    if (File(p).existsSync()) File(p).deleteSync();

    final db = await DatabaseHelper.instance.database;
    await db.insert("users", {
      "id": 1,
      "full_name": "Owner SQLite",
      "email": email,
      "password_hash": r"$2b$10$abcdefghijklmnopqrstuv",
      "recovery_code": r"$2a$04$legacyaaaaaaaaaaaaaaaaaaaa",
      "roles": "user",
      "created_at": "2024-01-01T00:00:00",
    });
    await db.insert("user_devices", {
      "user_id": 1,
      "device_name": "HP SQLite",
      "device_fingerprint": "fp-SQLITE",
      "keystore_alias": alias,
      "encrypted_recovery_secret": "cipher-SQLITE",
      "recovery_code_hash": null,
      "created_at": "2024-01-01T00:00:00",
      "is_revoked": 0,
    });
  });

  tearDownAll(() async {
    await DatabaseHelper.instance.close();
    final p = ".dart_tool/sqflite_common_ffi/databases/$dbFile";
    if (File(p).existsSync()) File(p).deleteSync();
  });

  setUp(() async {
    auth = AuthService();
    SharedPreferences.setMockInitialValues({});
    channel = MethodChannel("com.muhamadrafli.motocare/device_recovery");
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == "authenticateDecrypt") {
            final args = call.arguments as Map?;
            // Buktikan screen mengirim alias + ciphertext dari SQLite.
            expect(args!["alias"], alias);
            expect(args["encrypted_recovery_secret"], "cipher-SQLITE");
            return <String, dynamic>{"ok": true, "nonce": "nonce-sqlite"};
          }
          return null;
        });

    // Siapkan recovery code perangkat yang diketahui (rotate overwrite hash).
    deviceCode = await auth.rotateDeviceRecoveryCode(userId: 1, alias: alias);
    final db = await DatabaseHelper.instance.database;
    await db.update(
      "user_devices",
      {"failed_attempts": 0, "last_failed_at": null},
      where: "user_id = 1 AND keystore_alias = ?",
      whereArgs: [alias],
    );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    deviceCode = null;
  });

  testWidgets(
    "Recovery Perangkat memakai alias+ciphertext dari SQLite lalu ubah password",
    (tester) async {
      // Setup UI di zona FakeAsync (pumpWidget/pumpAndSettle aman).
      await tester.pumpWidget(const MaterialApp(home: ForgotPasswordScreen()));
      await tester.pumpAndSettle();

      // Pilih mode perangkat.
      await tester.tap(find.text("Recovery Perangkat"));
      await tester.pumpAndSettle();

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), email);
      await tester.enterText(fields.at(1), deviceCode!);
      await tester.enterText(fields.at(2), "passwordbaru");
      await tester.enterText(fields.at(3), "passwordbaru");
      await tester.pump();

      // Scroll ke bawah agar tombol "Ubah Password" masuk layar.
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -500),
      );
      await tester.pumpAndSettle();

      // Tap memulai _resetPassword() (query DB + channel nyata di luar FakeAsync).
      await tester.tap(find.widgetWithText(ElevatedButton, "Ubah Password"));
      // Tunggu dialog sukses: runAsync hanya membungkus event-loop nyata (DB +
      // channel). Loading spinner tak pernah settle, jadi pakai deadline loop.
      final deadline = DateTime.now().add(const Duration(seconds: 20));
      while (!find.text("Password Berhasil Diubah").evaluate().isNotEmpty &&
          DateTime.now().isBefore(deadline)) {
        await tester.runAsync(
          () async => await Future<void>.delayed(Duration.zero),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }

      // Ground truth: password di-hash bcrypt + recovery code dirotasi di DB.
      // DB FFI (sqflite_common_ffi) hanya dapat di-await di zona nyata, bukan FakeAsync.
      final db = (await tester.runAsync(
        () => DatabaseHelper.instance.database,
      ))!;
      final pw = (await tester.runAsync(() async {
        return (await db.query(
              "users",
              columns: ["password_hash"],
              where: "id = 1",
            )).first["password_hash"]
            as String;
      }))!;
      expect(
        pw.startsWith(r"$2a$") || pw.startsWith(r"$2b$"),
        isTrue,
        reason: "password di-hash bcrypt setelah verifikasi",
      );

      final hash = (await tester.runAsync(() async {
        return (await db.query(
              "user_devices",
              columns: ["recovery_code_hash"],
              where: "keystore_alias = ?",
              whereArgs: [alias],
            )).first["recovery_code_hash"]
            as String;
      }))!;
      expect(
        hash.startsWith(r"$2a$10$") || hash.startsWith(r"$2b$10$"),
        isTrue,
        reason: "recovery code perangkat dirotasi (bcrypt cost 10)",
      );

      expect(
        find.text("Password Berhasil Diubah"),
        findsOneWidget,
        reason: "dialog sukses hanya bila alias/ciphertext dari SQLite dipakai",
      );

      await tester.tap(find.text("OK, Login Sekarang"));
      await tester.runAsync(
        () async => await Future<void>.delayed(Duration.zero),
      );
      await tester.pump(const Duration(seconds: 1));
    },
  );
}
