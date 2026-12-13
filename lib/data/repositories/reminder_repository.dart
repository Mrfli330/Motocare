import 'package:sqflite/sqflite.dart';
import 'package:motocare/data/database/database_helper.dart';
import 'package:motocare/data/models/reminder_model.dart';

class ReminderRepository {
  static final ReminderRepository instance = ReminderRepository._init();

  ReminderRepository._init();

  Future<Database> get _db async => DatabaseHelper.instance.database;

  Future<int> insertReminder(ReminderModel reminder) async {
    final db = await _db;
    return db.insert('reminders', reminder.toMap());
  }

  Future<ReminderModel?> getReminder(int id, {int? userId}) async {
    final db = await _db;
    final where = userId == null ? 'id = ?' : 'id = ? AND user_id = ?';
    final args = userId == null ? <Object?>[id] : <Object?>[id, userId];
    final maps = await db.query(
      'reminders',
      where: where,
      whereArgs: args,
      limit: 1,
    );
    if (maps.isEmpty) return null;
    return ReminderModel.fromMap(maps.first);
  }

  Future<List<ReminderModel>> getAllReminders(int userId) async {
    final db = await _db;
    final maps = await db.query(
      'reminders',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: "CASE status WHEN 'Hari Ini' THEN 0 WHEN 'Terlewat' THEN 1 WHEN 'Akan Datang' THEN 2 ELSE 3 END, target_date ASC, target_odometer ASC",
    );
    return maps.map(ReminderModel.fromMap).toList();
  }

  Future<List<ReminderModel>> getRemindersByStatus(
    int userId,
    String status,
  ) async {
    final db = await _db;
    final maps = await db.query(
      'reminders',
      where: 'user_id = ? AND status = ?',
      whereArgs: [userId, status],
      orderBy: 'target_date ASC',
    );
    return maps.map(ReminderModel.fromMap).toList();
  }

  /// Pengingat kilometer yang belum selesai dan targetnya sudah tercapai
  /// oleh kilometer terakhir yang tercatat.
  Future<List<ReminderModel>> getReachedOdometerReminders(
    int userId,
    int currentOdometer,
  ) async {
    final db = await _db;
    final maps = await db.query(
      'reminders',
      where: 'user_id = ? AND status != ? AND target_odometer IS NOT NULL AND target_odometer <= ?',
      whereArgs: [userId, 'Selesai', currentOdometer],
      orderBy: 'target_odometer ASC',
    );
    return maps.map(ReminderModel.fromMap).toList();
  }

  Future<int> updateReminder(ReminderModel reminder) async {
    final db = await _db;
    return db.update(
      'reminders',
      reminder.toMap(),
      where: 'id = ? AND user_id = ?',
      whereArgs: [reminder.id, reminder.userId],
    );
  }

  Future<int> updateStatus(int id, int userId, String status) async {
    final db = await _db;
    return db.update(
      'reminders',
      {'status': status},
      where: 'id = ? AND user_id = ?',
      whereArgs: [id, userId],
    );
  }

  Future<int> deleteReminder(int id, int userId) async {
    final db = await _db;
    return db.delete(
      'reminders',
      where: 'id = ? AND user_id = ?',
      whereArgs: [id, userId],
    );
  }
}
