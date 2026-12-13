import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:motocare/data/database/database_helper.dart';

/// Verifikasi migrasi v11 (tabel user_devices) non-destruktif.
///
/// Menggunakan sqflite_common_ffi dengan nama file database terpisah agar
/// tidak menyentuh data pengguna nyata.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await DatabaseHelper.instance.close();
    DatabaseHelper.setDatabaseFileNameForTest(
      'motocare_user_devices_migration_test.db',
    );
  });

  tearDownAll(() async {
    await DatabaseHelper.instance.close();
  });

  test(
    'DB di-upgrade ke v11 dengan tabel user_devices + kolom lengkap',
    () async {
      final db = await DatabaseHelper.instance.database;

      final tables = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table' AND name='user_devices'",
      );
      expect(
        tables,
        hasLength(1),
        reason: 'Tabel user_devices harus dibuat saat upgrade',
      );

      final cols = await db.rawQuery("PRAGMA table_info(user_devices)");
      final names = cols.map((r) => r['name'] as String).toSet();
      expect(
        names,
        containsAll(<String>[
          'id',
          'user_id',
          'device_name',
          'device_fingerprint',
          'keystore_alias',
          'encrypted_recovery_secret',
          'recovery_code_hash',
          'created_at',
          'is_revoked',
        ]),
      );

      // Upgrade v11 tidak boleh membuat baris user_devices lama.
      final rows = await db.query('user_devices');
      expect(
        rows,
        isEmpty,
        reason: 'Upgrade v11 tidak boleh membuat baris user_devices lama',
      );

      // Data akun lama tetap utuh: tabel users tidak berubah.
      final userCols = await db.rawQuery('PRAGMA table_info(users)');
      final userColNames = userCols.map((r) => r['name'] as String).toSet();
      expect(
        userColNames,
        containsAll(<String>['id', 'email', 'password_hash']),
      );
    },
  );

  test('user_devices menerima insert dan FK CASCADE ke users', () async {
    final db = await DatabaseHelper.instance.database;

    final userId = await db.insert('users', {
      'full_name': 'Pakai Migrasi',
      'email': 'mig@example.com',
      'password_hash': r'$2b$10$abcdefghijklmnop',
      'roles': 'user',
      'created_at': '2026-12-06T00:00:00.000Z',
    });

    await db.insert('user_devices', {
      'user_id': userId,
      'device_name': 'HP-1',
      'device_fingerprint': 'fp-aaaa',
      'keystore_alias': 'motocare_device_${userId}_fp-aaaa',
      'encrypted_recovery_secret': 'ciphertext-base64',
      'recovery_code_hash': r'$2b$10$xxxxxxxxxxxxxxxx',
      'created_at': '2026-12-06T00:00:00.000Z',
      'is_revoked': 0,
    });

    final rows = await db.query(
      'user_devices',
      where: 'user_id = ?',
      whereArgs: [userId],
    );
    expect(rows, hasLength(1));

    // FK CASCADE: hapus user -> perangkat ikut terhapus.
    await db.delete('users', where: 'id = ?', whereArgs: [userId]);
    final remaining = await db.query(
      'user_devices',
      where: 'user_id = ?',
      whereArgs: [userId],
    );
    expect(
      remaining,
      isEmpty,
      reason: 'ON DELETE CASCADE dari users harus menghapus user_devices',
    );
  });
}
