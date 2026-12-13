import "dart:io";

import "package:flutter/material.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:sqflite_common_ffi/sqflite_ffi.dart";

import "package:motocare/data/database/database_helper.dart";
import "package:motocare/data/models/user_model.dart";
import "package:motocare/features/settings/device_recovery_screen.dart";
import "package:shared_preferences/shared_preferences.dart";

/// Regression test: UI menampilkan status Keystore (StrongBox/TEE/software)
/// yang dikembalikan native Android lewat method channel, bukan assume.
void main() {
  const dbFile = 'motocare_dr_status_test.db';

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await DatabaseHelper.instance.close();
    DatabaseHelper.setDatabaseFileNameForTest(dbFile);
    final p = '.dart_tool/sqflite_common_ffi/databases/$dbFile';
    if (File(p).existsSync()) File(p).deleteSync();
    final db = await DatabaseHelper.instance.database;
    await db.insert('users', {
      'id': 1,
      'full_name': 'Owner Test',
      'email': 'owner-test@example.com',
      'password_hash': 'x',
      'roles': 'owner',
      'created_at': '2024-01-01T00:00:00',
    });
  });

  TestWidgetsFlutterBinding.ensureInitialized();

  late MethodChannel channel;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    channel = MethodChannel("com.muhamadrafli.motocare/device_recovery");

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          final args = call.arguments as Map?;
          if (call.method == "checkDeviceKey") {
            return args!["alias"] == "known-alias"
                ? <String, dynamic>{
                    "exists": true,
                    "hardwareBacked": false,
                    "keyUsable": true,
                  }
                : <String, dynamic>{
                    "exists": false,
                    "hardwareBacked": false,
                    "keyUsable": false,
                  };
          }
          if (call.method == "registerDevice") {
            return <String, dynamic>{
              "alias": "motocare_device_1_fp-a",
              "device_id": "fp-a",
              "encrypted_recovery_secret": "ciphertext-base64",
              "nonce": "nonce-device-a",
              "keystore_backed": "software",
            };
          }
          if (call.method == "authenticateDecrypt") {
            return <String, dynamic>{"ok": true, "nonce": "nonce-device-a"};
          }
          if (call.method == "checkBiometricSupport") {
            return true; // DEVICE_CREDENTIAL (PIN) tersedia meski fingerprint tidak ada
          }
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Future<void> pumpScreen(WidgetTester tester) async {
    await tester.runAsync(() async {
      await tester.pumpWidget(
        MaterialApp(
          home: DeviceRecoveryScreen(
            user: UserModel(
              id: 1,
              fullName: "Owner Test",
              email: "owner-test@example.com",
              passwordHash: "x",
              roles: const ["owner"],
              createdAt: "2024-01-01",
            ),
          ),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 600));
    });
    await tester.pump();
    final err = tester.takeException();
    if (err != null) throw err;
  }

  testWidgets("registerDevice menampilkan status Keystore software-backed", (
    tester,
  ) async {
    await pumpScreen(tester);

    expect(find.text("Daftarkan Perangkat Ini"), findsOneWidget);

    await tester.tap(find.text("Daftarkan Perangkat Ini"));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 600));
    });
    await tester.pump();

    expect(
      find.textContaining("software-backed"),
      findsOneWidget,
      reason: "Emulator (software-backed) harus ditampilkan akurat, bukan StrongBox/TEE.",
    );
  });

  testWidgets("PIN-only (tanpa fingerprint) tetap bisa Pulihkan Akses", (
    tester,
  ) async {
    await pumpScreen(tester);

    // checkBiometricSupport di mock native return true (DEVICE_CREDENTIAL
    // tersedia). UI wajib menampilkan jalur autentikasi perangkat aktif
    // — label harus menyebut PIN, tidak hanya sidik jari.
    expect(
      find.text("Autentikasi Perangkat"),
      findsOneWidget,
      reason: "Label Autentikasi Perangkat menggantikan label Biometrik.",
    );
    expect(
      find.textContaining("PIN"),
      findsOneWidget,
      reason: "Teks label harus menyebut PIN (kredensial layar).",
    );
    expect(
      find.text("Biometrik"),
      findsNothing,
      reason: "Label lama 'Biometrik' tidak boleh muncul lagi.",
    );

    // registerDevice membuat record user_devices + alias keystore. Setelah
    // register, 'Pulihkan Akses' wajib aktif dan memakai DEVICE_CREDENTIAL.
    await tester.tap(find.text("Daftarkan Perangkat Ini"));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 600));
    });
    await tester.pump();

    expect(
      find.text("Pulihkan Akses"),
      findsOneWidget,
      reason: "Record tersedia => tombol Pulihkan Akses aktif.",
    );
    expect(
      find.textContaining("Tersedia (PIN/sidik jari)"),
      findsOneWidget,
      reason: "Label harus menyebut PIN sebagai jalur autentikasi perangkat.",
    );

    await tester.tap(find.text("Pulihkan Akses"));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 600));
    });
    await tester.pump();

    expect(
      find.textContaining("Perangkat terverifikasi"),
      findsOneWidget,
      reason: "authenticateDecrypt (DEVICE_CREDENTIAL/PIN) harus sukses.",
    );
  });
}
