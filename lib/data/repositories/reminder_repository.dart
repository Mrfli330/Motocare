import 'package:sqflite/sqflite.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:motocare/data/database/database_helper.dart';
import 'package:motocare/data/models/reminder_model.dart';
import 'package:motocare/services/supabase_service.dart';

class ReminderRepository {
  static final ReminderRepository instance = ReminderRepository._init();

  ReminderRepository._init() : _clientOverride = null;

  ReminderRepository({SupabaseClient? clientOverride})
      : _clientOverride = clientOverride;

  static final RegExp _uuidRegex = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  final SupabaseClient? _clientOverride;

  SupabaseClient? get _client =>
      _clientOverride ?? SupabaseService.instance?.client;

  String? get _authUid => _client?.auth.currentUser?.id;

  bool get _useSupabase => _client != null && _authUid != null;

  Future<Database> get _db async => DatabaseHelper.instance.database;

  String? _validUuidOrNull(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    if (trimmed.isEmpty || !_uuidRegex.hasMatch(trimmed)) return null;
    return trimmed;
  }

  ReminderModel _fromSupabaseRow(
    Map<String, dynamic> row, {
    required int fallbackUserId,
  }) {
    return ReminderModel(
      id: (row['id'] as num?)?.toInt(),
      userId: fallbackUserId,
      motorcycleId: row['motorcycle_id'] as String?,
      title: row['title'] as String? ?? '',
      description: row['description'] as String?,
      targetDate: row['target_date'] as String?,
      targetOdometer: (row['target_odometer'] as num?)?.toInt(),
      status: row['status'] as String? ?? 'Akan Datang',
      createdAt: row['created_at'] as String? ?? '',
    );
  }

  Map<String, dynamic> _toSupabasePayload(
    ReminderModel reminder, {
    required String authUid,
    bool includeCreatedAt = false,
  }) {
    final map = <String, dynamic>{
      'user_id': authUid,
      'motorcycle_id': _validUuidOrNull(reminder.motorcycleId),
      'title': reminder.title,
      'description': reminder.description,
      'target_date': reminder.targetDate,
      'target_odometer': reminder.targetOdometer,
      'status': reminder.status,
    };
    if (includeCreatedAt) {
      map['created_at'] = reminder.createdAt.isNotEmpty
          ? reminder.createdAt
          : DateTime.now().toUtc().toIso8601String();
    }
    return map;
  }

  static int _statusOrder(String status) {
    switch (status) {
      case 'Hari Ini':
        return 0;
      case 'Terlewat':
        return 1;
      case 'Akan Datang':
        return 2;
      default:
        return 3;
    }
  }

  static int _compareReminder(ReminderModel a, ReminderModel b) {
    final s = _statusOrder(a.status).compareTo(_statusOrder(b.status));
    if (s != 0) return s;
    final ad = a.targetDate ?? '\uffff';
    final bd = b.targetDate ?? '\uffff';
    final dc = ad.compareTo(bd);
    if (dc != 0) return dc;
    final ao = a.targetOdometer ?? 999999999;
    final bo = b.targetOdometer ?? 999999999;
    return ao.compareTo(bo);
  }

  Future<int> insertReminder(ReminderModel reminder) async {
    if (_useSupabase) {
      final row = await _client!
          .from('reminders')
          .insert(
            _toSupabasePayload(reminder, authUid: _authUid!, includeCreatedAt: true),
          )
          .select('id')
          .single();
      return (row['id'] as num).toInt();
    }
    final db = await _db;
    return db.insert('reminders', reminder.toMap());
  }

  Future<ReminderModel?> getReminder(int id, {int? userId}) async {
    if (_useSupabase) {
      final row = await _client!
          .from('reminders')
          .select()
          .eq('id', id)
          .eq('user_id', _authUid!)
          .maybeSingle();
      if (row == null) return null;
      return _fromSupabaseRow(row, fallbackUserId: userId ?? 0);
    }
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
    if (_useSupabase) {
      final rows = await _client!
          .from('reminders')
          .select()
          .eq('user_id', _authUid!);
      final list = rows
          .map((e) => _fromSupabaseRow(e, fallbackUserId: userId))
          .toList()
        ..sort(_compareReminder);
      return list;
    }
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
    if (_useSupabase) {
      final rows = await _client!
          .from('reminders')
          .select()
          .eq('user_id', _authUid!)
          .eq('status', status)
          .order('target_date', ascending: true);
      return rows
          .map((e) => _fromSupabaseRow(e, fallbackUserId: userId))
          .toList();
    }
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
    if (_useSupabase) {
      final rows = await _client!
          .from('reminders')
          .select()
          .eq('user_id', _authUid!)
          .neq('status', 'Selesai')
          .not('target_odometer', 'is', null)
          .lte('target_odometer', currentOdometer)
          .order('target_odometer', ascending: true);
      return rows
          .map((e) => _fromSupabaseRow(e, fallbackUserId: userId))
          .toList();
    }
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
    if (_useSupabase) {
      if (reminder.id == null) return 0;
      await _client!
          .from('reminders')
          .update(_toSupabasePayload(reminder, authUid: _authUid!))
          .eq('id', reminder.id!)
          .eq('user_id', _authUid!);
      return 1;
    }
    final db = await _db;
    return db.update(
      'reminders',
      reminder.toMap(),
      where: 'id = ? AND user_id = ?',
      whereArgs: [reminder.id, reminder.userId],
    );
  }

  Future<int> updateStatus(int id, int userId, String status) async {
    if (_useSupabase) {
      await _client!
          .from('reminders')
          .update({'status': status})
          .eq('id', id)
          .eq('user_id', _authUid!);
      return 1;
    }
    final db = await _db;
    return db.update(
      'reminders',
      {'status': status},
      where: 'id = ? AND user_id = ?',
      whereArgs: [id, userId],
    );
  }

  Future<int> deleteReminder(int id, int userId) async {
    if (_useSupabase) {
      await _client!
          .from('reminders')
          .delete()
          .eq('id', id)
          .eq('user_id', _authUid!);
      return 1;
    }
    final db = await _db;
    return db.delete(
      'reminders',
      where: 'id = ? AND user_id = ?',
      whereArgs: [id, userId],
    );
  }
}
