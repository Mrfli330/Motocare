import "package:supabase_flutter/supabase_flutter.dart";
import "../database/database_helper.dart";
import "../models/maintenance_record_model.dart";
import "../../core/constants/service_types.dart";
import "../../services/supabase_service.dart";

class MaintenanceRepository {
  static final RegExp _uuidRegex = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  final SupabaseClient? _clientOverride;

  MaintenanceRepository({SupabaseClient? clientOverride})
      : _clientOverride = clientOverride;

  SupabaseClient? get _client =>
      _clientOverride ?? SupabaseService.instance?.client;

  String? get _authUid => _client?.auth.currentUser?.id;

  bool get _useSupabase => _client != null && _authUid != null;

  String? _validUuidOrNull(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    if (trimmed.isEmpty || !_uuidRegex.hasMatch(trimmed)) return null;
    return trimmed;
  }

  MaintenanceRecord _fromSupabaseRow(
    Map<String, dynamic> row, {
    required int fallbackUserId,
  }) {
    return MaintenanceRecord(
      id: (row['id'] as num?)?.toInt(),
      userId: fallbackUserId,
      motorcycleId: row['motorcycle_id'] as String?,
      serviceType: row['service_type'] as String? ?? 'Lainnya',
      title: row['title'] as String?,
      serviceDate: row['service_date'] as String? ?? '',
      odometer: (row['odometer'] as num?)?.toInt() ?? 0,
      cost: (row['cost'] as num?)?.toInt() ?? 0,
      notes: row['notes'] as String?,
      createdAt: row['created_at'] as String?,
      updatedAt: row['updated_at'] as String?,
    );
  }

  Map<String, dynamic> _toSupabasePayload(
    MaintenanceRecord record, {
    required String authUid,
    bool includeCreatedAt = false,
  }) {
    final map = <String, dynamic>{
      'user_id': authUid,
      'motorcycle_id': _validUuidOrNull(record.motorcycleId),
      'service_type': record.serviceType,
      'title': record.title,
      'service_date': record.serviceDate,
      'odometer': record.odometer,
      'cost': record.cost,
      'notes': record.notes,
      'updated_at': record.updatedAt ?? DateTime.now().toUtc().toIso8601String(),
    };
    if (includeCreatedAt) {
      map['created_at'] =
          record.createdAt ?? DateTime.now().toUtc().toIso8601String();
    }
    return map;
  }

  Future<int> insert(MaintenanceRecord record) async {
    if (_useSupabase) {
      final row = await _client!
          .from('maintenance_records')
          .insert(_toSupabasePayload(record, authUid: _authUid!, includeCreatedAt: true))
          .select('id')
          .single();
      return (row['id'] as num).toInt();
    }
    final db = await DatabaseHelper.instance.database;
    return db.insert("maintenance_records", record.toMap());
  }

  Future<List<MaintenanceRecord>> getAll(int userId) async {
    if (_useSupabase) {
      final rows = await _client!
          .from('maintenance_records')
          .select()
          .eq('user_id', _authUid!)
          .order('service_date', ascending: false);
      return rows
          .map((e) => _fromSupabaseRow(e, fallbackUserId: userId))
          .toList();
    }
    final db = await DatabaseHelper.instance.database;
    final results = await db.query(
      "maintenance_records",
      where: "user_id = ?",
      whereArgs: [userId],
      orderBy: "service_date DESC",
    );
    return results.map((e) => MaintenanceRecord.fromMap(e)).toList();
  }

  Future<MaintenanceRecord?> getById(int id, int userId) async {
    if (_useSupabase) {
      final row = await _client!
          .from('maintenance_records')
          .select()
          .eq('id', id)
          .eq('user_id', _authUid!)
          .maybeSingle();
      if (row == null) return null;
      return _fromSupabaseRow(row, fallbackUserId: userId);
    }
    final db = await DatabaseHelper.instance.database;
    final results = await db.query(
      "maintenance_records",
      where: "id = ? AND user_id = ?",
      whereArgs: [id, userId],
    );
    if (results.isEmpty) return null;
    return MaintenanceRecord.fromMap(results.first);
  }

  Future<int> update(MaintenanceRecord record) async {
    if (_useSupabase) {
      if (record.id == null) return 0;
      await _client!
          .from('maintenance_records')
          .update(_toSupabasePayload(record, authUid: _authUid!))
          .eq('id', record.id!)
          .eq('user_id', _authUid!);
      return 1;
    }
    final db = await DatabaseHelper.instance.database;
    return db.update(
      "maintenance_records",
      record.toMap(),
      where: "id = ? AND user_id = ?",
      whereArgs: [record.id, record.userId],
    );
  }

  Future<int> delete(int id, int userId) async {
    if (_useSupabase) {
      await _client!
          .from('maintenance_records')
          .delete()
          .eq('id', id)
          .eq('user_id', _authUid!);
      return 1;
    }
    final db = await DatabaseHelper.instance.database;
    return db.delete(
      "maintenance_records",
      where: "id = ? AND user_id = ?",
      whereArgs: [id, userId],
    );
  }

  /// Pencarian catatan. Query dicocokkan dengan nama canonical (Indonesia)
  /// maupun nama lama (Inggris) agar data lama tetap ditemukan.
  Future<List<MaintenanceRecord>> search(int userId, String query) async {
    if (_useSupabase) {
      final rows = await _client!
          .from('maintenance_records')
          .select()
          .eq('user_id', _authUid!)
          .ilike('service_type', '%$query%')
          .order('service_date', ascending: false);
      return rows
          .map((e) => _fromSupabaseRow(e, fallbackUserId: userId))
          .toList();
    }
    final db = await DatabaseHelper.instance.database;
    final results = await db.rawQuery(
      """
      SELECT * FROM maintenance_records
      WHERE user_id = ? AND service_type LIKE ? COLLATE NOCASE
      ORDER BY service_date DESC
      """,
      [userId, "%$query%"],
    );
    return results.map((e) => MaintenanceRecord.fromMap(e)).toList();
  }

  /// Filter berdasarkan jenis perawatan. Mencakup nama canonical dan nama lama.
  Future<List<MaintenanceRecord>> filterByType(int userId, String type) async {
    final variants = ServiceTypes.variantsOf(ServiceTypes.canonical(type));
    if (_useSupabase) {
      final rows = await _client!
          .from('maintenance_records')
          .select()
          .eq('user_id', _authUid!)
          .inFilter('service_type', variants)
          .order('service_date', ascending: false);
      return rows
          .map((e) => _fromSupabaseRow(e, fallbackUserId: userId))
          .toList();
    }
    final db = await DatabaseHelper.instance.database;
    final placeholders = List.filled(variants.length, "?").join(", ");
    final results = await db.rawQuery(
      """
      SELECT * FROM maintenance_records
      WHERE user_id = ? AND service_type IN ($placeholders)
      ORDER BY service_date DESC
      """,
      [userId, ...variants],
    );
    return results.map((e) => MaintenanceRecord.fromMap(e)).toList();
  }

  /// Ambil catatan dengan kilometer valid terakhir (berdasarkan tanggal)
  Future<MaintenanceRecord?> getLastWithOdometer(int userId) async {
    if (_useSupabase) {
      final row = await _client!
          .from('maintenance_records')
          .select()
          .eq('user_id', _authUid!)
          .gt('odometer', 0)
          .order('service_date', ascending: false)
          .order('id', ascending: false)
          .limit(1)
          .maybeSingle();
      if (row == null) return null;
      return _fromSupabaseRow(row, fallbackUserId: userId);
    }
    final db = await DatabaseHelper.instance.database;
    final results = await db.query(
      "maintenance_records",
      where: "user_id = ? AND odometer > 0",
      whereArgs: [userId],
      orderBy: "service_date DESC, id DESC",
      limit: 1,
    );
    if (results.isEmpty) return null;
    return MaintenanceRecord.fromMap(results.first);
  }

  /// Ambil semua catatan dengan pengurutan opsional
  Future<List<MaintenanceRecord>> getAllWithOrder(
    int userId, {
    String orderBy = "service_date",
    String sortOrder = "DESC",
  }) async {
    final validOrders = ["service_date", "odometer"];
    final order = validOrders.contains(orderBy) ? orderBy : "service_date";
    final asc = sortOrder.toUpperCase() == "ASC";
    if (_useSupabase) {
      final rows = await _client!
          .from('maintenance_records')
          .select()
          .eq('user_id', _authUid!)
          .order(order, ascending: asc);
      return rows
          .map((e) => _fromSupabaseRow(e, fallbackUserId: userId))
          .toList();
    }
    final db = await DatabaseHelper.instance.database;
    final results = await db.query(
      "maintenance_records",
      where: "user_id = ?",
      whereArgs: [userId],
      orderBy: "$order ${asc ? "ASC" : "DESC"}",
    );
    return results.map((e) => MaintenanceRecord.fromMap(e)).toList();
  }
}
