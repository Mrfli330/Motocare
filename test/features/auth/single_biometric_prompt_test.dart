import "dart:io";

import "package:flutter/material.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:motocare/data/database/database_helper.dart";
import "package:motocare/data/models/user_model.dart";
import "package:motocare/features/settings/device_recovery_screen.dart";
import "package:shared_preferences/shared_preferences.dart";
import "package:sqflite_common_ffi/sqflite_ffi.dart";

/// Regression (Requirement 10): pastikan alur "Pulihkan Akses" hanya memanggil
/// metode `authenticateDecrypt` sekali (satu proses BiometricPrompt), tanpa
/// memanggil self-test / testKeyUsage terpisah yang memicu dialog ganda.
void main() {
  const dbFile = "motocare_single_prompt_test.db";
  // DeviceIdentityService membaca dari SharedPreferences key "motocare_device_id".
  // Alias = "motocare_device_<userId>_<deviceId>".
  // Catatan: DeviceIdentityService hanya menerima deviceId length >= 32.
  const deviceId = "0123456789abcdef0123456789abcdef";
  const alias = "motocare_device_1_0123456789abcdef0123456789abcdef";

  TestWidgetsFlutterBinding.ensureInitialized();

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
      "full_name": "Single Prompt Test",
      "email": "single@example.com",
      "password_hash": "x",
      "roles": "user",
      "created_at": "2024-01-01T00:00:00",
    });
    await db.insert("user_devices", {
      "user_id": 1,
      "device_name": "HP Test",
      "device_fingerprint": "fp-single",
      "keystore_alias": alias,
      "encrypted_recovery_secret": "hybrid:v1:fake-secret",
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

  testWidgets(
    "Pulihkan Akses memanggil authenticateDecrypt tepat sekali (satu prompt)",
    (tester) async {
      SharedPreferences.setMockInitialValues({"motocare_device_id": deviceId});

      final channel = MethodChannel(
        "com.muhamadrafli.motocare/device_recovery",
      );
      int authenticateDecryptCalls = 0;
      int testKeyUsageCalls = 0;

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == "checkDeviceKey") {
              return <String, dynamic>{
                "exists": true,
                "hardwareBacked": true,
                "keyUsable": true,
              };
            }
            if (call.method == "testKeyUsage") {
              testKeyUsageCalls++;
              return <String, dynamic>{
                "status": "valid",
                "hardwareBacked": true,
              };
            }
            if (call.method == "authenticateDecrypt") {
              authenticateDecryptCalls++;
              return <String, dynamic>{"ok": true, "nonce": "nonce-single"};
            }
            return null;
          });

      await tester.runAsync(() async {
        await tester.pumpWidget(
          MaterialApp(
            home: DeviceRecoveryScreen(
              user: UserModel(
                id: 1,
                fullName: "Single Prompt Test",
                email: "single@example.com",
                passwordHash: "x",
                roles: const ["user"],
                createdAt: "2024-01-01",
              ),
            ),
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 600));
      });
      await tester.pump();

      // Tap "Pulihkan Akses"
      expect(
        find.text("Pulihkan Akses"),
        findsOneWidget,
        reason: "Tombol Pulihkan Akses harus ada karena perangkat terdaftar.",
      );
      await tester.tap(find.text("Pulihkan Akses"));

      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 800));
      });
      await tester.pump();

      // Ground truth: testKeyUsage TIDAK boleh dipanggil saat "Pulihkan Akses"
      // (menghindari autentikasi ganda). authenticateDecrypt dipanggil tepat 1 kali.
      expect(
        testKeyUsageCalls,
        0,
        reason:
            "Self-test testKeyUsage tidak boleh dipanggil di alur pemulihan.",
      );
      expect(
        authenticateDecryptCalls,
        1,
        reason: "authenticateDecrypt wajib dipanggil tepat sekali.",
      );

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    },
  );
}
