import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:motocare/data/database/database_helper.dart";
import "package:motocare/services/auth_service.dart";
import "package:sqflite_common_ffi/sqflite_ffi.dart";

/// Menambah user + device dengan alias unik agar test tidak saling bergantung.
Future<(int userId, String alias)> seedUserAndDevice(String tag) async {
  final db = await DatabaseHelper.instance.database;
  final userId = await db.insert("users", {
    "full_name": "Tester $tag",
    "email": "$tag@example.com",
    "password_hash": r"$2b$10$abcdefghijklmnopqrstuv",
    "recovery_code": r"$2a$04$abcdefghijklmnopqrstuv",
    "roles": "user",
    "created_at": DateTime.now().toIso8601String(),
  });
  final alias = "motocare_device_${userId}_$tag";
  await db.insert("user_devices", {
    "user_id": userId,
    "device_name": "Test Device $tag",
    "device_fingerprint": "fp-$tag",
    "keystore_alias": alias,
    "encrypted_recovery_secret": "cipher-$tag",
    "created_at": DateTime.now().toIso8601String(),
    "is_revoked": 0,
  });
  return (userId, alias);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AuthService auth;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;

    // Database test terpisah agar tidak mengganggu DB produksi / test lain.
    DatabaseHelper.setDatabaseFileNameForTest("auth_device_recovery_test.db");
  });

  setUp(() async {
    auth = AuthService();
    // resetPasswordWithDeviceRecovery memanggil authenticateDecrypt (MethodChannel).
    // Mock native: decryption sukses (pengujian kode perangkat & DB tetap asli).
    final channel = MethodChannel("com.muhamadrafli.motocare/device_recovery");
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == "authenticateDecrypt") {
            return <String, dynamic>{"ok": true, "nonce": "nonce-test"};
          }
          return null;
        });
    final db = await DatabaseHelper.instance.database;
    await db.delete("user_devices");
    await db.delete("users");
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel("com.muhamadrafli.motocare/device_recovery"),
          null,
        );
  });

  tearDownAll(() async {
    await DatabaseHelper.instance.closeDatabase();
  });

  test("generateDeviceRecoveryCode menyimpan hash bcrypt cost 10 (bukan plaintext)", () async {
    final (userId, alias) = await seedUserAndDevice("gen");

    final code = await auth.generateDeviceRecoveryCode(
      userId: userId,
      alias: alias,
    );
    expect(code, isNotEmpty);
    expect(code.length, 8);

    final db = await DatabaseHelper.instance.database;
    final rows = await db.query(
      "user_devices",
      columns: ["recovery_code_hash"],
      where: "user_id = ? AND keystore_alias = ?",
      whereArgs: [userId, alias],
    );
    final stored = rows.first["recovery_code_hash"] as String;
    expect(stored, isNot(equals(code)));
    // bcrypt cost 10 -> prefix $2a$10$ atau $2b$10$
    expect(
      stored.startsWith(r"$2a$10$") || stored.startsWith(r"$2b$10$"),
      isTrue,
    );
  });

  test(
    "generateDeviceRecoveryCode kedua kali ditolak (reuse tidak diizinkan)",
    () async {
      final (userId, alias) = await seedUserAndDevice("reuse");
      await auth.generateDeviceRecoveryCode(userId: userId, alias: alias);

      expect(
        () => auth.generateDeviceRecoveryCode(userId: userId, alias: alias),
        throwsA(isA<Exception>()),
      );
    },
  );

  test("verifyDeviceRecoveryCode benar/salah", () async {
    final (userId, alias) = await seedUserAndDevice("verify");

    final code = await auth.generateDeviceRecoveryCode(
      userId: userId,
      alias: alias,
    );
    expect(
      await auth.verifyDeviceRecoveryCode(
        userId: userId,
        alias: alias,
        recoveryCode: code,
      ),
      isTrue,
    );
    expect(
      await auth.verifyDeviceRecoveryCode(
        userId: userId,
        alias: alias,
        recoveryCode: "WRONG1",
      ),
      isFalse,
    );
  });

  test("rotateDeviceRecoveryCode membatalkan kode lama", () async {
    final (userId, alias) = await seedUserAndDevice("rotate");

    final old = await auth.rotateDeviceRecoveryCode(
      userId: userId,
      alias: alias,
    );
    final newCode = await auth.rotateDeviceRecoveryCode(
      userId: userId,
      alias: alias,
    );

    expect(
      await auth.verifyDeviceRecoveryCode(
        userId: userId,
        alias: alias,
        recoveryCode: old,
      ),
      isFalse,
    );
    expect(
      await auth.verifyDeviceRecoveryCode(
        userId: userId,
        alias: alias,
        recoveryCode: newCode,
      ),
      isTrue,
    );
  });

  test("resetPasswordWithDeviceRecovery mengganti password (bcrypt) tanpa menghapus users.recovery_code", () async {
    final (userId, alias) = await seedUserAndDevice("reset");

    final code = await auth.rotateDeviceRecoveryCode(
      userId: userId,
      alias: alias,
    );
    final newCode = await auth.resetPasswordWithDeviceRecovery(
      email: "reset@example.com",
      alias: alias,
      deviceId: "fp-reset",
      encryptedRecoverySecret: "cipher-reset",
      deviceRecoveryCode: code,
      newPassword: "newpass1",
    );
    expect(newCode, isNotEmpty);

    final db = await DatabaseHelper.instance.database;
    final user = await db.query(
      "users",
      columns: ["password_hash", "recovery_code"],
      where: "id = ?",
      whereArgs: [userId],
    );
    final pwd = user.first["password_hash"] as String;
    final legacy = user.first["recovery_code"] as String;
    expect(pwd.startsWith(r"$2a$") || pwd.startsWith(r"$2b$"), isTrue);
    expect(pwd, isNot(contains("newpass1")));
    // mekanisme lama TIDAK dihapus
    expect(legacy, equals(r"$2a$04$abcdefghijklmnopqrstuv"));
  });

  test("rotasi recovery code perangkat A tidak mengubah perangkat B", () async {
    final (userIdA, aliasA) = await seedUserAndDevice("devA");
    // Perangkat B untuk user yang sama (alias unik, user lain tidak peduli).
    final db = await DatabaseHelper.instance.database;
    const aliasB = "motocare_device_B_extra";
    await db.insert("user_devices", {
      "user_id": userIdA,
      "device_name": "Test Device B",
      "device_fingerprint": "fp-B",
      "keystore_alias": aliasB,
      "encrypted_recovery_secret": "cipher-B",
      "created_at": DateTime.now().toIso8601String(),
      "is_revoked": 0,
    });
    final codeA = await auth.generateDeviceRecoveryCode(
      userId: userIdA,
      alias: aliasA,
    );
    final codeB = await auth.generateDeviceRecoveryCode(
      userId: userIdA,
      alias: aliasB,
    );

    // Reset via perangkat A -> hanya kode A yang dirotasi.
    await auth.resetPasswordWithDeviceRecovery(
      email: "devA@example.com",
      alias: aliasA,
      deviceId: "fp-devA",
      encryptedRecoverySecret: "cipher-devA",
      deviceRecoveryCode: codeA,
      newPassword: "newpassA",
    );

    // Kode A lama invalid, kode B TIDAK berubah (masih valid).
    expect(
      await auth.verifyDeviceRecoveryCode(
        userId: userIdA,
        alias: aliasA,
        recoveryCode: codeA,
      ),
      isFalse,
    );
    expect(
      await auth.verifyDeviceRecoveryCode(
        userId: userIdA,
        alias: aliasB,
        recoveryCode: codeB,
      ),
      isTrue,
    );
  });

  test(
    "autentikasi crypto gagal -> password & recovery code TIDAK berubah",
    () async {
      final (userId, alias) = await seedUserAndDevice("cryptofail");
      final code = await auth.generateDeviceRecoveryCode(
        userId: userId,
        alias: alias,
      );

      // Override channel: authenticateDecrypt mengembalikan ok=false.
      final channel = MethodChannel(
        "com.muhamadrafli.motocare/device_recovery",
      );
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == "authenticateDecrypt") {
              return <String, dynamic>{"ok": false};
            }
            return null;
          });

      final db = await DatabaseHelper.instance.database;
      final before = await db.query(
        "users",
        columns: ["password_hash"],
        where: "id = ?",
        whereArgs: [userId],
      );
      final hashBefore = before.first["password_hash"] as String;

      await expectLater(
        auth.resetPasswordWithDeviceRecovery(
          email: "cryptofail@example.com",
          alias: alias,
          deviceId: "fp-cryptofail",
          encryptedRecoverySecret: "cipher-cryptofail",
          deviceRecoveryCode: code,
          newPassword: "newpass1",
        ),
        throwsA(isA<Exception>()),
      );

      final after = await db.query(
        "users",
        columns: ["password_hash"],
        where: "id = ?",
        whereArgs: [userId],
      );
      expect(
        after.first["password_hash"],
        hashBefore,
        reason: "password tidak boleh berubah saat auth crypto gagal",
      );
      // Recovery code perangkat masih valid (tidak dirotasi).
      expect(
        await auth.verifyDeviceRecoveryCode(
          userId: userId,
          alias: alias,
          recoveryCode: code,
        ),
        isTrue,
      );
    },
  );

  test("perangkat dicabut ditolak sebelum verifikasi", () async {
    final (userId, alias) = await seedUserAndDevice("revoked");
    final code = await auth.generateDeviceRecoveryCode(
      userId: userId,
      alias: alias,
    );

    final db = await DatabaseHelper.instance.database;
    await db.update(
      "user_devices",
      {"is_revoked": 1},
      where: "user_id = ? AND keystore_alias = ?",
      whereArgs: [userId, alias],
    );

    await expectLater(
      auth.resetPasswordWithDeviceRecovery(
        email: "revoked@example.com",
        alias: alias,
        deviceId: "fp-revoked",
        encryptedRecoverySecret: "cipher-revoked",
        deviceRecoveryCode: code,
        newPassword: "newpass1",
      ),
      throwsA(isA<Exception>()),
    );
  });

  test("kode perangkat lama invalid setelah reset, kode baru valid", () async {
    final (userId, alias) = await seedUserAndDevice("rotateok");
    final oldCode = await auth.generateDeviceRecoveryCode(
      userId: userId,
      alias: alias,
    );

    final newCode = await auth.resetPasswordWithDeviceRecovery(
      email: "rotateok@example.com",
      alias: alias,
      deviceId: "fp-rotateok",
      encryptedRecoverySecret: "cipher-rotateok",
      deviceRecoveryCode: oldCode,
      newPassword: "newpass1",
    );

    expect(
      await auth.verifyDeviceRecoveryCode(
        userId: userId,
        alias: alias,
        recoveryCode: oldCode,
      ),
      isFalse,
      reason: "kode lama harus invalid setelah reset",
    );
    expect(
      await auth.verifyDeviceRecoveryCode(
        userId: userId,
        alias: alias,
        recoveryCode: newCode,
      ),
      isTrue,
      reason: "kode baru (ditampilkan sekali) harus valid",
    );
  });

  test("resetPasswordWithDeviceRecovery menolak kode salah", () async {
    final (userId, alias) = await seedUserAndDevice("resetbad");

    await auth.rotateDeviceRecoveryCode(userId: userId, alias: alias);
    expect(
      () => auth.resetPasswordWithDeviceRecovery(
        email: "resetbad@example.com",
        alias: alias,
        deviceId: "fp-resetbad",
        encryptedRecoverySecret: "cipher-resetbad",
        deviceRecoveryCode: "WRONG1",
        newPassword: "newpass1",
      ),
      throwsA(isA<Exception>()),
    );
  });

  test("findUserIdByEmail menemukan id", () async {
    final (userId, _) = await seedUserAndDevice("find");

    expect(await auth.findUserIdByEmail("find@example.com"), userId);
    expect(await auth.findUserIdByEmail("unknown@example.com"), isNull);
  });
}
