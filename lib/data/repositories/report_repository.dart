import '../database/database_helper.dart';
import '../models/report_model.dart';

class ReportRepository {
  Future<int> insert(ReportModel report) async {
    final db = await DatabaseHelper.instance.database;
    return db.insert('reports', report.toMap());
  }

  Future<List<ReportModel>> getAll(int userId) async {
    final db = await DatabaseHelper.instance.database;
    final results = await db.query(
      'reports',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'created_at DESC',
    );
    return results.map((e) => ReportModel.fromMap(e)).toList();
  }

  Future<ReportModel?> getById(int id, int userId) async {
    final db = await DatabaseHelper.instance.database;
    final results = await db.query(
      'reports',
      where: 'id = ? AND user_id = ?',
      whereArgs: [id, userId],
    );
    if (results.isEmpty) return null;
    return ReportModel.fromMap(results.first);
  }

  Future<int> delete(int id, int userId) async {
    final db = await DatabaseHelper.instance.database;
    return db.delete(
      'reports',
      where: 'id = ? AND user_id = ?',
      whereArgs: [id, userId],
    );
  }
}
