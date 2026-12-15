import 'package:bcrypt/bcrypt.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:motocare/data/database/database_helper.dart';
import 'package:motocare/services/auth_service.dart';

/// Migrasi v11 -> v12 (rate limiting: failed_attempts/last_failed_at).
///
/// Skenario: database versi LAMA (v11) dibuat dengan skema sebelum kolom
/// rate limiting, lalu dibuka oleh DatabaseHelper (versi 12) sehingga
/// onUpgrade v11->v12 dijalankan. Mensimulasikan update aplikasi pada
/// pengguna lama. File database test dihapus sebelum tiap fixture agar
/// tidak terjadi downgrade destruktif (versi 12 -> 11) pada file yang sama.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// Kode recovery yang di-hash REAL (bcrypt) agar verifikasi
  /// BCrypt.checkpw tidak melempar exception pada hash palsu.
  final legacyAccountCode = 'LAMACODE'; // users.recovery_code
  final legacyDeviceCode = 'PERANGKAT1'; // user_devices.recovery_code_hash

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  /// Hapus file database test (path yang sama dengan helper).
  Future<void> deleteTestDb() async {
    await DatabaseHelper.instance.closeDatabase();
    final path = await DatabaseHelper.instance.databasePath;
    await databaseFactoryFfi.deleteDatabase(path);
  }

  setUp(() async {
    await deleteTestDb();
    // Mock MethodChannel native authenticateDecrypt (return ok -> sukses).
    final channel = MethodChannel("com.muhamadrafli.motocare/device_recovery");
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == "authenticateDecrypt") {
            return <String, dynamic>{"ok": true, "nonce": "nonce-migration"};
          }
          return null;
        });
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

  /// Skema v11 tanpa kolom rate limiting (opsional: sertakan kolomnya untuk
  /// mensimulasikan migrasi parsial — kolom sudah ada, versi masih 11).
  Future<void> createV11Database({bool withRateLimitColumns = false}) async {
    await deleteTestDb();
    final path = await DatabaseHelper.instance.databasePath;
    final rateLimitUsers = withRateLimitColumns
        ? ', failed_attempts INTEGER NOT NULL DEFAULT 0, last_failed_at TEXT'
        : '';
    final rateLimitDevices = withRateLimitColumns
        ? ', failed_attempts INTEGER NOT NULL DEFAULT 0, last_failed_at TEXT'
        : '';

    final db = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 11,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE users (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              full_name TEXT NOT NULL,
              email TEXT NOT NULL UNIQUE,
              password_hash TEXT NOT NULL,
              password_salt TEXT,
              recovery_code TEXT,
              roles TEXT NOT NULL DEFAULT 'user',
              created_at TEXT NOT NULL$rateLimitUsers
            )
          ''');
          await db.execute('''
            CREATE TABLE user_devices (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              user_id INTEGER NOT NULL,
              device_name TEXT NOT NULL,
              device_fingerprint TEXT NOT NULL,
              keystore_alias TEXT NOT NULL UNIQUE,
              encrypted_recovery_secret TEXT NOT NULL,
              recovery_code_hash TEXT,
              created_at TEXT NOT NULL,
              is_revoked INTEGER NOT NULL DEFAULT 0$rateLimitDevices,
              FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
            )
          ''');
          // Data lama yang wajib bertahan.
          final uid = await db.insert('users', {
            'full_name': 'Pengguna Lama',
            'email': 'lama@example.com',
            'password_hash': r'$2b$10$abcdefghijklmnopqrstuv',
            'recovery_code': BCrypt.hashpw(
              legacyAccountCode,
              BCrypt.gensalt(logRounds: 4),
            ),
            'roles': 'user',
            'created_at': '2026-01-01T00:00:00.000Z',
          });
          await db.insert('user_devices', {
            'user_id': uid,
            'device_name': 'HP Lama',
            'device_fingerprint': 'fp-v11',
            'keystore_alias': 'motocare_device_${uid}_fp-v11',
            'encrypted_recovery_secret': 'cipher-v11',
            'recovery_code_hash': BCrypt.hashpw(
              legacyDeviceCode,
              BCrypt.gensalt(logRounds: 4),
            ),
            'created_at': '2026-01-01T00:00:00.000Z',
            'is_revoked': 0,
          });
        },
        onUpgrade: (db, oldVersion, newVersion) async {},
      ),
    );
    await db.close();
  }

  test(
    'v11 -> v12 menambahkan kolom failed_attempts & last_failed_at',
    () async {
      await createV11Database();

      // Buka dengan helper versi 12 -> memicu onUpgrade v11->v12.
      final db = await DatabaseHelper.instance.database;

      final userCols = (await db.rawQuery('PRAGMA table_info(users)'))
          .map((r) => r['name'] as String)
          .toSet();
      expect(
        userCols,
        containsAll(<String>['failed_attempts', 'last_failed_at']),
      );

      final deviceCols = (await db.rawQuery('PRAGMA table_info(user_devices)'))
          .map((r) => r['name'] as String)
          .toSet();
      expect(
        deviceCols,
        containsAll(<String>['failed_attempts', 'last_failed_at']),
      );

      final version = await db.getVersion();
      expect(version, greaterThanOrEqualTo(12));
    },
  );

  test('Data lama tetap utuh setelah upgrade v11 -> v12', () async {
    await createV11Database();
    final db = await DatabaseHelper.instance.database;

    final users = await db.query('users');
    expect(users, hasLength(1));
    expect(users.first['email'], 'lama@example.com');
    expect(users.first['full_name'], 'Pengguna Lama');
    // users.recovery_code TIDAK boleh dihapus/ubah (hash asli tetap).
    expect(
      (users.first['recovery_code'] as String).startsWith(r'$2'),
      isTrue,
      reason: 'recovery_code tetap tersimpan sebagai hash',
    );
    expect(users.first['password_hash'], r'$2b$10$abcdefghijklmnopqrstuv');

    final devices = await db.query('user_devices');
    expect(devices, hasLength(1));
    expect(devices.first['keystore_alias'], 'motocare_device_1_fp-v11');
    expect(devices.first['encrypted_recovery_secret'], 'cipher-v11');
    expect(
      (devices.first['recovery_code_hash'] as String).startsWith(r'$2'),
      isTrue,
    );
    expect(devices.first['is_revoked'], 0);

    // Nilai default kolom baru tidak merusak baris lama.
    expect(users.first['failed_attempts'], 0);
    expect(users.first['last_failed_at'], isNull);
  });

  test(
    'migrasi idempotent: kolom sudah ada (migrasi parsial) tidak error',
    () async {
      // Simulasi kasus nyata di HP: kolom sudah ditambahkan proses sebelumnya
      // tetapi versi DB masih 11 -> onUpgrade v12 harus melewati ALTER.
      await createV11Database(withRateLimitColumns: true);

      final db = await DatabaseHelper.instance.database;
      final version = await db.getVersion();
      expect(version, greaterThanOrEqualTo(12));

      // Kolom tidak ganda: tepat satu entri per nama di PRAGMA table_info.
      final userCols = (await db.rawQuery('PRAGMA table_info(users)'))
          .map((r) => r['name'] as String)
          .toList();
      expect(userCols.where((c) => c == 'failed_attempts'), hasLength(1));
      expect(userCols.where((c) => c == 'last_failed_at'), hasLength(1));

      // Buka-tutup-buka lagi: versi tetap >= 12, tidak ada upgrade, tidak error.
      await DatabaseHelper.instance.closeDatabase();
      final db2 = await DatabaseHelper.instance.database;
      expect(await db2.getVersion(), greaterThanOrEqualTo(12));
      final users = await db2.query('users');
      expect(users.first['email'], 'lama@example.com');
    },
  );

  test('lockout 3x salah -> terkunci (rate limiting v12)', () async {
    await createV11Database();

    final auth = AuthService();
    final email = 'lama@example.com';
    // verifyRecoveryCode: kode salah -> false (counter naik), lockout -> throw.
    expect(
      await auth.verifyRecoveryCode(email: email, recoveryCode: 'SALAH'),
      isFalse,
    );
    expect(
      await auth.verifyRecoveryCode(email: email, recoveryCode: 'SALAH'),
      isFalse,
    );
    // Percobaan 3: failed_attempts menjadi 3 (masih false, belum lockout).
    expect(
      await auth.verifyRecoveryCode(email: email, recoveryCode: 'SALAH'),
      isFalse,
    );

    final db = await DatabaseHelper.instance.database;
    final rows = await db.query(
      'users',
      columns: ['failed_attempts', 'last_failed_at'],
    );
    expect(rows.first['failed_attempts'], 3);
    expect(rows.first['last_failed_at'], isNotNull);

    // Percobaan 4: threshold 3 tercapai -> lockout 5 menit (throw).
    expect(
      () => auth.verifyRecoveryCode(email: email, recoveryCode: 'SALAH'),
      throwsA(
        isA<Exception>().having(
          (e) => e.toString().toLowerCase(),
          'pesan',
          matches(RegExp('terlalu banyak|menit')),
        ),
      ),
    );
  });

  test(
    'Forgot Password (device recovery) tanpa error DB setelah upgrade v12',
    () async {
      await createV11Database();

      final auth = AuthService();
      // resetPasswordWithDeviceRecovery membaca failed_attempts/last_failed_at
      // dari user_devices; setelah upgrade kolom ada -> tidak boleh
      // 'no such column'. Kode salah -> gagal normal (bukan error skema).
      await expectLater(
        auth.resetPasswordWithDeviceRecovery(
          email: 'lama@example.com',
          alias: 'motocare_device_1_fp-v11',
          deviceId: 'fp-v11',
          encryptedRecoverySecret: 'cipher-v11',
          deviceRecoveryCode: 'SALAH',
          newPassword: 'passwordbaru1',
        ),
        throwsA(isA<Exception>()),
      );

      final db = await DatabaseHelper.instance.database;
      // Password lama tidak berubah karena kode salah.
      final users = await db.query('users', columns: ['password_hash']);
      expect(users.first['password_hash'], r'$2b$10$abcdefghijklmnopqrstuv');

      // Counter gagal di user_devices naik (rate limiting perangkat aktif).
      final devices = await db.query(
        'user_devices',
        columns: ['failed_attempts'],
      );
      expect(devices.first['failed_attempts'], 1);
    },
  );

  test(
    'alur lengkap: reset password sukses dengan kode benar & login kode baru',
    () async {
      await createV11Database();

      final auth = AuthService();
      final newDeviceCode = await auth.resetPasswordWithDeviceRecovery(
        email: 'lama@example.com',
        alias: 'motocare_device_1_fp-v11',
        deviceId: 'fp-v11',
        encryptedRecoverySecret: 'cipher-v11',
        deviceRecoveryCode: legacyDeviceCode,
        newPassword: 'passwordbaru1',
      );
      expect(newDeviceCode, isNotEmpty);

      final db = await DatabaseHelper.instance.database;
      final users = await db.query(
        'users',
        columns: ['password_hash', 'recovery_code'],
      );
      // Password baru bcrypt, recovery_code akun TIDAK disentuh.
      final pwd = users.first['password_hash'] as String;
      expect(pwd.startsWith(r'$2a$') || pwd.startsWith(r'$2b$'), isTrue);
      expect(
        (users.first['recovery_code'] as String).startsWith(r'$2'),
        isTrue,
      );

      // Kode perangkat lama invalid, kode baru valid.
      final devices = await db.query(
        'user_devices',
        columns: ['recovery_code_hash', 'failed_attempts'],
      );
      final oldGone = await auth.verifyDeviceRecoveryCode(
        userId: 1,
        alias: 'motocare_device_1_fp-v11',
        recoveryCode: legacyDeviceCode,
      );
      expect(oldGone, isFalse);
      final newOk = await auth.verifyDeviceRecoveryCode(
        userId: 1,
        alias: 'motocare_device_1_fp-v11',
        recoveryCode: newDeviceCode,
      );
      expect(newOk, isTrue);
      expect(
        devices.first['failed_attempts'],
        0,
        reason: 'counter direset setelah keberhasilan',
      );
    },
  );
}
