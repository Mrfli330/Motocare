import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:motocare/data/database/database_helper.dart';

/// Uji migrasi database legacy v11 ke v12 (tanpa widget / tanpa fake-async,
/// sehingga I/O file & SQLite berjalan di event-loop nyata dan tidak hang).

Future<void> resetDatabase() async {
  await DatabaseHelper.instance.closeDatabase();
  DatabaseHelper.setDatabaseFileNameForTest('migrate_v11_to_v12.db');
  final path = await DatabaseHelper.instance.databasePath;
  final file = File(path);
  if (await file.exists()) {
    await file.delete();
  }
}

Future<Database> createV11Database(String path) async {
  return databaseFactoryFfiNoIsolate.openDatabase(
    path,
    options: OpenDatabaseOptions(
      version: 11,
      onCreate: (db, v) async {
        await db.execute('''
          CREATE TABLE users (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            full_name TEXT NOT NULL,
            email TEXT NOT NULL UNIQUE,
            password_hash TEXT NOT NULL,
            created_at TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE maintenance_records (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            user_id INTEGER NOT NULL,
            service_type TEXT NOT NULL,
            title TEXT,
            service_date TEXT NOT NULL,
            odometer INTEGER NOT NULL,
            cost INTEGER NOT NULL,
            notes TEXT,
            created_at TEXT NOT NULL,
            FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
          )
        ''');
        await db.insert('users', {
          'full_name': 'Lama User',
          'email': 'lama@example.com',
          'password_hash': 'x',
          'created_at': '2026-01-01T00:00:00.000Z',
        });
        await db.insert('maintenance_records', {
          'user_id': 1,
          'service_type': 'Tune Up',
          'service_date': '2026-05-01T00:00:00.000Z',
          'odometer': 5000,
          'cost': 50000,
          'created_at': '2026-05-01T00:00:00.000Z',
        });
      },
    ),
  );
}

void main() {
  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
    await resetDatabase();
  });

  setUp(() async {
    await resetDatabase();
  });

  tearDownAll(() async {
    await DatabaseHelper.instance.closeDatabase();
  });

  test(
    'migrasi v11 -> v12: data lama tetap ada, kolom baru terpasang',
    () async {
      // 1) Buat file DB v11 (tanpa user_devices, tanpa failed_attempts)
      final path = await DatabaseHelper.instance.databasePath;
      final v11db = await createV11Database(path);
      await v11db.close();

      // 2) Buka via DatabaseHelper (versi 12) — harus sukses tanpa exception
      final db = await DatabaseHelper.instance.database;

      // Data legacy tetap ada
      final users = await db.query('users');
      expect(users.length, 1);
      final records = await db.query(
        'maintenance_records',
        where: 'user_id = ?',
        whereArgs: [1],
      );
      expect(records.length, 1);
      expect(records.first['service_type'], 'Tune Up');

      // Kolom rate-limiting v12 terpasang di tabel users
      final userCols = (await db.rawQuery('PRAGMA table_info(users)'))
          .map((r) => r['name'])
          .toSet();
      expect(
        userCols.contains('failed_attempts'),
        true,
        reason: 'kolom failed_attempts harus ditambahkan migrasi v12',
      );
      expect(
        userCols.contains('last_failed_at'),
        true,
        reason: 'kolom last_failed_at harus ditambahkan migrasi v12',
      );

      await DatabaseHelper.instance.closeDatabase();
    },
  );

  test(
    'migrasi v11 tanpa user_devices tetap tidak crash (guard tabel)',
    () async {
      final path = await DatabaseHelper.instance.databasePath;
      final v11db = await createV11Database(path);
      await v11db.close();

      // Harus terbuka tanpa exception meskipun user_devices belum ada
      final db = await DatabaseHelper.instance.database;
      expect(db, isNotNull);
      await DatabaseHelper.instance.closeDatabase();
    },
  );
}
