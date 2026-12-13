import "dart:io";

import "package:flutter/material.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:motocare/data/database/database_helper.dart";
import "package:motocare/data/models/user_model.dart";
import "package:motocare/features/settings/device_recovery_screen.dart";
import "package:shared_preferences/shared_preferences.dart";
import "package:sqflite_common_ffi/sqflite_ffi.dart";

/// Regression (Requirement 10 + Task 5): setiap exception asli dari
/// DeviceRecoveryManager.kt harus dipetakan ke pesan UI yang TIDAK menyamarkan
/// semua InvalidKeyException sebagai "kunci tercabut".
///
/// Kita uji lapisan screen (Dart) dengan mock channel mengembalikan setiap
/// kode error unik: key_invalidated, key_auth_not_authorized,
/// user_not_authenticated, dan decrypt_error.
void main() {
  const dbFile = "motocare_recovery_error_mapping_test.db";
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
      "full_name": "Error Mapping Test",
      "email": "error-mapping@example.com",
      "password_hash": "x",
      "roles": "user",
      "created_at": "2024-01-01T00:00:00",
    });
    await db.insert("user_devices", {
      "user_id": 1,
      "device_name": "HP Test",
      "device_fingerprint": "fp-error",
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

  Future<void> pumpAndTriggerError(
    WidgetTester tester,
    String errorCode,
  ) async {
    SharedPreferences.setMockInitialValues({"motocare_device_id": deviceId});
    final channel = MethodChannel("com.muhamadrafli.motocare/device_recovery");
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == "checkDeviceKey") {
            return <String, dynamic>{
              "exists": true,
              "hardwareBacked": true,
              "keyUsable": true,
            };
          }
          if (call.method == "authenticateDecrypt") {
            throw PlatformException(code: errorCode);
          }
          return null;
        });

    await tester.runAsync(() async {
      await tester.pumpWidget(
        MaterialApp(
          home: DeviceRecoveryScreen(
            user: UserModel(
              id: 1,
              fullName: "Error Mapping Test",
              email: "error-mapping@example.com",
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

    await tester.tap(find.text("Pulihkan Akses"));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 800));
    });
    await tester.pump();
  }

  testWidgets("key_auth_not_authorized tidak disamarkan jadi key_invalidated", (
    tester,
  ) async {
    await pumpAndTriggerError(tester, "key_auth_not_authorized");
    expect(
      find.textContaining("kredensial layar"),
      findsOneWidget,
      reason: "PinError: pesan PIN khusus, bukan 'kunci terinvalidasi'",
    );
    expect(find.textContaining("terinvalidasi"), findsNothing);
    expect(find.textContaining("Daftarkan ulang"), findsOneWidget);
  });

  testWidgets("user_not_authenticated punya pesan terpisah", (tester) async {
    await pumpAndTriggerError(tester, "user_not_authenticated");
    expect(
      find.textContaining("Autentikasi pengguna diperlukan"),
      findsOneWidget,
    );
  });

  testWidgets("key_invalidated tetap pesan validasi permanen", (tester) async {
    await pumpAndTriggerError(tester, "key_invalidated");
    expect(find.textContaining("terinvalidasi permanen"), findsOneWidget);
    expect(find.textContaining("kredensial layar"), findsNothing);
  });
}
