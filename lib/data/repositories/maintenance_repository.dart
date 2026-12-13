import "../database/database_helper.dart";
import "../models/maintenance_record_model.dart";
import "../../core/constants/service_types.dart";

class MaintenanceRepository {
  Future<int> insert(MaintenanceRecord record) async {
    final db = await DatabaseHelper.instance.database;
    return db.insert("maintenance_records", record.toMap());
  }

  Future<List<MaintenanceRecord>> getAll(int userId) async {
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
    final db = await DatabaseHelper.instance.database;
    return db.update(
      "maintenance_records",
      record.toMap(),
      where: "id = ? AND user_id = ?",
      whereArgs: [record.id, record.userId],
    );
  }

  Future<int> delete(int id, int userId) async {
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
    final db = await DatabaseHelper.instance.database;
    final variants = ServiceTypes.variantsOf(ServiceTypes.canonical(type));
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
    final db = await DatabaseHelper.instance.database;
    final validOrders = ["service_date", "odometer"];
    final order = validOrders.contains(orderBy) ? orderBy : "service_date";
    final asc = sortOrder.toUpperCase() == "ASC";
    final results = await db.query(
      "maintenance_records",
      where: "user_id = ?",
      whereArgs: [userId],
      orderBy: "$order ${asc ? "ASC" : "DESC"}",
    );
    return results.map((e) => MaintenanceRecord.fromMap(e)).toList();
  }
}
