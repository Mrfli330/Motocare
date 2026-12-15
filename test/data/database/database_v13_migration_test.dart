import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:motocare/data/database/database_helper.dart';
import 'package:motocare/data/models/maintenance_record_model.dart';
import 'package:motocare/data/models/reminder_model.dart';

void main() {
  Future<void> resetDb() async {
    await DatabaseHelper.instance.closeDatabase();
    DatabaseHelper.setDatabaseFileNameForTest('migrate_v12_to_v13.db');
    final path = await DatabaseHelper.instance.databasePath;
    final file = File(path);
    if (await file.exists()) {
      await file.delete();
    }
  }

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
    await resetDb();
  });

  setUp(() async {
    await resetDb();
  });

  tearDownAll(() async {
    await DatabaseHelper.instance.closeDatabase();
  });

  test('v12 -> v13 adds motorcycle_id to maintenance_records and reminders', () async {
    final path = await DatabaseHelper.instance.databasePath;
    final v12db = await databaseFactoryFfiNoIsolate.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 12,
        onCreate: (db, v) async {
          await db.execute('''
            CREATE TABLE users (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              full_name TEXT NOT NULL,
              email TEXT NOT NULL UNIQUE,
              password_hash TEXT NOT NULL,
              password_salt TEXT,
              recovery_code TEXT,
              roles TEXT NOT NULL DEFAULT 'user',
              created_at TEXT NOT NULL,
              failed_attempts INTEGER NOT NULL DEFAULT 0,
              last_failed_at TEXT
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
              updated_at TEXT
            )
          ''');
          await db.execute('''
            CREATE TABLE reminders (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              user_id INTEGER NOT NULL,
              title TEXT NOT NULL,
              description TEXT,
              target_date TEXT,
              target_odometer INTEGER,
              status TEXT NOT NULL DEFAULT 'Akan Datang',
              created_at TEXT NOT NULL
            )
          ''');
          await db.insert('users', {
            'full_name': 'User v12',
            'email': 'v12@example.com',
            'password_hash': 'x',
            'roles': 'user',
            'created_at': '2026-01-01T00:00:00Z',
          });
          await db.insert('maintenance_records', {
            'user_id': 1,
            'service_type': 'Ganti Oli',
            'service_date': '2026-01-02',
            'odometer': 1000,
            'cost': 50000,
            'created_at': '2026-01-02T00:00:00Z',
          });
        },
      ),
    );
    await v12db.close();

    final db = await DatabaseHelper.instance.database;
    expect(await db.getVersion(), 13);

    final mrCols = (await db.rawQuery('PRAGMA table_info(maintenance_records)'))
        .map((r) => r['name'] as String)
        .toSet();
    expect(mrCols.contains('motorcycle_id'), true);

    final remCols = (await db.rawQuery('PRAGMA table_info(reminders)'))
        .map((r) => r['name'] as String)
        .toSet();
    expect(remCols.contains('motorcycle_id'), true);

    final record = MaintenanceRecord(
      userId: 1,
      motorcycleId: 'moto-uuid-1',
      serviceType: 'Servis Berkala',
      serviceDate: '2026-12-14',
      odometer: 2500,
      cost: 75000,
      createdAt: '2026-12-14T00:00:00Z',
    );
    await db.insert('maintenance_records', record.toMap());
    final rows = await db.query('maintenance_records');
    expect(rows.length, 2);
    expect(MaintenanceRecord.fromMap(rows.last).motorcycleId, 'moto-uuid-1');

    final reminder = ReminderModel(
      userId: 1,
      motorcycleId: 'moto-uuid-1',
      title: 'Ganti Oli',
      targetOdometer: 5000,
      status: 'Akan Datang',
      createdAt: '2026-12-14T00:00:00Z',
    );
    await db.insert('reminders', reminder.toMap());
    final remRows = await db.query('reminders');
    expect(ReminderModel.fromMap(remRows.first).motorcycleId, 'moto-uuid-1');
  });
}
