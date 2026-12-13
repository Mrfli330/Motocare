import "../database/database_helper.dart";
import "../models/inventory_item_model.dart";
import "../models/stock_transaction_model.dart";

class InventoryRepository {
  Future<int> insertItem(InventoryItem item) async {
    final db = await DatabaseHelper.instance.database;
    return db.insert("inventory", item.toMap());
  }

  Future<List<InventoryItem>> getAll(int ownerId) async {
    final db = await DatabaseHelper.instance.database;
    final results = await db.query(
      "inventory",
      where: "owner_id = ? AND is_archived = 0",
      whereArgs: [ownerId],
      orderBy: "item_name ASC",
    );
    return results.map((e) => InventoryItem.fromMap(e)).toList();
  }

  Future<List<InventoryItem>> search(int ownerId, String query) async {
    final db = await DatabaseHelper.instance.database;
    final results = await db.query(
      "inventory",
      where: "owner_id = ? AND item_name LIKE ? AND is_archived = 0",
      whereArgs: [ownerId, "%$query%"],
      orderBy: "item_name ASC",
    );
    return results.map((e) => InventoryItem.fromMap(e)).toList();
  }

  Future<List<InventoryItem>> filterByCategory(
    int ownerId,
    String category,
  ) async {
    final db = await DatabaseHelper.instance.database;
    final results = await db.query(
      "inventory",
      where: "owner_id = ? AND category = ? AND is_archived = 0",
      whereArgs: [ownerId, category],
      orderBy: "item_name ASC",
    );
    return results.map((e) => InventoryItem.fromMap(e)).toList();
  }

  Future<InventoryItem?> getById(int id, int ownerId) async {
    final db = await DatabaseHelper.instance.database;
    final results = await db.query(
      "inventory",
      where: "id = ? AND owner_id = ?",
      whereArgs: [id, ownerId],
    );
    if (results.isEmpty) return null;
    return InventoryItem.fromMap(results.first);
  }

  Future<int> updateItem(InventoryItem item) async {
    final db = await DatabaseHelper.instance.database;
    return db.update(
      "inventory",
      item.toMap(),
      where: "id = ? AND owner_id = ?",
      whereArgs: [item.id, item.ownerId],
    );
  }

  Future<int> deleteItem(int id, int ownerId) async {
    final db = await DatabaseHelper.instance.database;
    return db.delete(
      "inventory",
      where: "id = ? AND owner_id = ?",
      whereArgs: [id, ownerId],
    );
  }

  Future<int> countTransactions(int inventoryId, int ownerId) async {
    final db = await DatabaseHelper.instance.database;
    final results = await db.query(
      "stock_transactions",
      where: "inventory_id = ? AND owner_id = ?",
      whereArgs: [inventoryId, ownerId],
    );
    return results.length;
  }

  Future<bool> hasTransactions(int inventoryId, int ownerId) async {
    final count = await countTransactions(inventoryId, ownerId);
    return count > 0;
  }

  Future<void> archiveItem(int id, int ownerId) async {
    final db = await DatabaseHelper.instance.database;
    await db.update(
      "inventory",
      {"is_archived": 1, "updated_at": DateTime.now().toIso8601String()},
      where: "id = ? AND owner_id = ?",
      whereArgs: [id, ownerId],
    );
  }

  Future<bool> itemCodeExists(
    int ownerId,
    String code, {
    int? excludeId,
  }) async {
    final db = await DatabaseHelper.instance.database;
    final results = await db.query(
      "inventory",
      where: excludeId != null
          ? "owner_id = ? AND item_code = ? AND id != ?"
          : "owner_id = ? AND item_code = ?",
      whereArgs: excludeId != null
          ? [ownerId, code, excludeId]
          : [ownerId, code],
    );
    return results.isNotEmpty;
  }

  Future<List<String>> getCategories(int ownerId) async {
    final db = await DatabaseHelper.instance.database;
    final results = await db.rawQuery(
      "SELECT DISTINCT category FROM inventory WHERE owner_id = ? AND is_archived = 0 ORDER BY category",
      [ownerId],
    );
    return results.map((e) => e["category"] as String).toList();
  }

  // Stock operations
  Future<void> stockIn({
    required int inventoryId,
    required int ownerId,
    required int quantity,
    required String date,
    String? notes,
  }) async {
    final db = await DatabaseHelper.instance.database;
    await db.transaction((txn) async {
      await txn.insert("stock_transactions", {
        "inventory_id": inventoryId,
        "owner_id": ownerId,
        "transaction_type": "IN",
        "quantity": quantity,
        "transaction_date": date,
        "notes": notes,
        "created_at": DateTime.now().toIso8601String(),
      });

      await txn.rawUpdate(
        "UPDATE inventory SET stock = stock + ?, updated_at = ? WHERE id = ? AND owner_id = ?",
        [quantity, DateTime.now().toIso8601String(), inventoryId, ownerId],
      );
    });
  }

  Future<void> stockOut({
    required int inventoryId,
    required int ownerId,
    required int quantity,
    required String date,
    String? notes,
  }) async {
    final db = await DatabaseHelper.instance.database;
    await db.transaction((txn) async {
      // Check current stock
      final results = await txn.query(
        "inventory",
        columns: ["stock"],
        where: "id = ? AND owner_id = ?",
        whereArgs: [inventoryId, ownerId],
      );
      if (results.isEmpty) throw Exception("Item not found.");
      final currentStock = results.first["stock"] as int;
      if (quantity > currentStock) {
        throw Exception("Outgoing quantity exceeds available stock.");
      }

      await txn.insert("stock_transactions", {
        "inventory_id": inventoryId,
        "owner_id": ownerId,
        "transaction_type": "OUT",
        "quantity": quantity,
        "transaction_date": date,
        "notes": notes,
        "created_at": DateTime.now().toIso8601String(),
      });

      await txn.rawUpdate(
        "UPDATE inventory SET stock = stock - ?, updated_at = ? WHERE id = ? AND owner_id = ?",
        [quantity, DateTime.now().toIso8601String(), inventoryId, ownerId],
      );
    });
  }

  /// Deletes a stock transaction and reverses its effect on the item stock.
  /// Runs inside a single SQLite transaction so both changes succeed or roll back together.
  Future<void> deleteTransaction(int transactionId, int ownerId) async {
    final db = await DatabaseHelper.instance.database;
    await db.transaction((txn) async {
      final txResults = await txn.query(
        "stock_transactions",
        where: "id = ? AND owner_id = ?",
        whereArgs: [transactionId, ownerId],
      );
      if (txResults.isEmpty) throw Exception("Transaksi tidak ditemukan.");

      final row = txResults.first;
      final inventoryId = row["inventory_id"] as int;
      final type = row["transaction_type"] as String;
      final quantity = row["quantity"] as int;

      final invResults = await txn.query(
        "inventory",
        columns: ["stock"],
        where: "id = ? AND owner_id = ?",
        whereArgs: [inventoryId, ownerId],
      );
      if (invResults.isEmpty) throw Exception("Barang tidak ditemukan.");
      final currentStock = invResults.first["stock"] as int;

      // Reversing an IN transaction reduces the stock, so guard against negative results.
      if (type == "IN" && quantity > currentStock) {
        throw Exception(
          "Stok tidak mencukupi untuk membatalkan transaksi ini.",
        );
      }

      // IN reversed -> stock - quantity, OUT reversed -> stock + quantity
      final stockAdjustment = type == "IN" ? -quantity : quantity;

      await txn.rawUpdate(
        "UPDATE inventory SET stock = stock + ?, updated_at = ? WHERE id = ? AND owner_id = ?",
        [
          stockAdjustment,
          DateTime.now().toIso8601String(),
          inventoryId,
          ownerId,
        ],
      );

      final deleted = await txn.delete(
        "stock_transactions",
        where: "id = ? AND owner_id = ?",
        whereArgs: [transactionId, ownerId],
      );
      if (deleted != 1) throw Exception("Transaksi gagal dihapus.");
    });
  }

  /// Mencatat penyesuaian stok manual (dari form Tambah/Edit Barang) sebagai
  /// baris riwayat transaksi. Stok item sendiri sudah diperbarui oleh
  /// [updateItem]; method ini hanya menambah catatan agar perubahan stok tetap
  /// terlacak di Riwayat Transaksi Stok.
  Future<void> recordStockAdjustment({
    required int inventoryId,
    required int ownerId,
    required int delta,
    required String date,
    String? notes,
  }) async {
    if (delta == 0) return;
    final db = await DatabaseHelper.instance.database;
    await db.insert("stock_transactions", {
      "inventory_id": inventoryId,
      "owner_id": ownerId,
      "transaction_type": delta > 0 ? "IN" : "OUT",
      "quantity": delta.abs(),
      "transaction_date": date,
      "notes": notes ?? "Penyesuaian stok manual",
      "created_at": DateTime.now().toIso8601String(),
    });
  }

  Future<List<StockTransaction>> getTransactions(
    int ownerId, {
    String? type,
  }) async {
    final db = await DatabaseHelper.instance.database;
    final results = await db.rawQuery("""
      SELECT st.*, i.item_name
      FROM stock_transactions st
      JOIN inventory i ON i.id = st.inventory_id
      WHERE st.owner_id = ?
      ${type != null ? "AND st.transaction_type = ?" : ""}
      ORDER BY st.transaction_date DESC, st.created_at DESC
    """, type != null ? [ownerId, type] : [ownerId]);

    return results.map((e) => StockTransaction.fromMap(e)).toList();
  }

  Future<List<StockTransaction>> getTransactionsWithItemName(
    int ownerId, {
    String? type,
  }) async {
    final db = await DatabaseHelper.instance.database;
    final results = await db.rawQuery("""
      SELECT st.*, i.item_name
      FROM stock_transactions st
      JOIN inventory i ON i.id = st.inventory_id
      WHERE st.owner_id = ?
      ${type != null ? "AND st.transaction_type = ?" : ""}
      ORDER BY st.transaction_date DESC, st.created_at DESC
    """, type != null ? [ownerId, type] : [ownerId]);

    return results.map((e) {
      final tx = StockTransaction.fromMap(e);
      return tx;
    }).toList();
  }
}
