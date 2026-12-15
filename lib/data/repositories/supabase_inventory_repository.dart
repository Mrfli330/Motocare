import 'package:motocare/data/models/inventory_model.dart';
import 'package:motocare/data/models/stock_transaction_model.dart';
import 'package:motocare/services/supabase_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Repository inventory online — Supabase `public.inventory_items` dan
/// `public.stock_transactions`.
///
/// RLS memastikan pemilik bengkel mengelola itemnya sendiri.
/// Stok tidak boleh negatif — lihat CHECK `stock >= 0` di tabel.
class SupabaseInventoryRepository {
  final SupabaseClient? _clientOverride;

  SupabaseInventoryRepository({SupabaseClient? clientOverride})
      : _clientOverride = clientOverride;

  SupabaseClient? get _client =>
      _clientOverride ?? SupabaseService.instance?.client;

  bool get isOnline => _client != null;

  /// Item bengkel (RLS memfilter baris yang boleh dibaca pemanggil).
  Future<List<InventoryModel>> listForWorkshop(String workshopId) async {
    final client = _client;
    if (client == null) return const <InventoryModel>[];
    final rows = await client
        .from('inventory_items')
        .select()
        .eq('workshop_id', workshopId)
        .eq('is_archived', false)
        .order('item_name');
    return rows.map(InventoryModel.fromJson).toList();
  }

  /// Item stok menipis (stok <= minimum_stock) untuk peringatan Owner.
  Future<List<InventoryModel>> listLowStock(String workshopId) async {
    final items = await listForWorkshop(workshopId);
    return items.where((i) => i.isLowStock).toList();
  }

  /// Tambah item baru; mengembalikan item tersimpan (id terisi).
  Future<InventoryModel> add(InventoryModel item) async {
    final client = _client;
    if (client == null) {
      throw Exception('Supabase belum terkonfigurasi (offline).');
    }
    final row = await client
        .from('inventory_items')
        .insert(item.toInsertMap())
        .select()
        .single();
    return InventoryModel.fromJson(row);
  }

  /// Update item yang sudah ada (berdasarkan id + workshop_id).
  Future<InventoryModel> update(InventoryModel item) async {
    final client = _client;
    if (client == null) {
      throw Exception('Supabase belum terkonfigurasi (offline).');
    }
    final row = await client
        .from('inventory_items')
        .update(item.toUpdateMap())
        .eq('id', item.id)
        .eq('workshop_id', item.workshopId)
        .select()
        .single();
    return InventoryModel.fromJson(row);
  }

  /// Arsipkan item (soft-delete: is_archived=true) agar tidak muncul di list.
  Future<void> archive(String inventoryId, String workshopId) async {
    final client = _client;
    if (client == null) {
      throw Exception('Supabase belum terkonfigurasi (offline).');
    }
    await client
        .from('inventory_items')
        .update({'is_archived': true, 'updated_at': DateTime.now().toUtc().toIso8601String()})
        .eq('id', inventoryId)
        .eq('workshop_id', workshopId);
  }

  /// Hapus item permanen.
  Future<void> delete(String inventoryId, String workshopId) async {
    final client = _client;
    if (client == null) {
      throw Exception('Supabase belum terkonfigurasi (offline).');
    }
    await client
        .from('inventory_items')
        .delete()
        .eq('id', inventoryId)
        .eq('workshop_id', workshopId);
  }

  /// Delta stok untuk transaksi: `in` +q, `out` −q, `adjustment` = quantity.
  static int applyDelta({
    required int currentStock,
    required StockTransactionModel transaction,
  }) =>
      currentStock + transaction.signedQuantity;

  /// Hasil harus >= 0 (CHECK constraint `stock >= 0`).
  static bool isValidDeltaResult(int nextStock) => nextStock >= 0;

  /// Catat transaksi stok lalu terapkan delta ke `inventory_items.stock`.
  /// Menolak jika stok hasil akan negatif.
  Future<StockTransactionModel> recordTransaction(
    StockTransactionModel transaction,
  ) async {
    final client = _client;
    if (client == null) {
      throw Exception('Supabase belum terkonfigurasi (offline).');
    }
    final current = await client
        .from('inventory_items')
        .select('stock')
        .eq('id', transaction.inventoryId)
        .eq('workshop_id', transaction.workshopId)
        .maybeSingle();
    if (current == null) {
      throw Exception('Item inventory tidak ditemukan.');
    }
    final currentStock = (current['stock'] as num?)?.toInt() ?? 0;
    final nextStock = applyDelta(
      currentStock: currentStock,
      transaction: transaction,
    );
    if (!isValidDeltaResult(nextStock)) {
      throw Exception('Stok tidak cukup untuk transaksi ini.');
    }
    final row = await client
        .from('stock_transactions')
        .insert(transaction.toInsertMap())
        .select()
        .single();
    await client
        .from('inventory_items')
        .update({'stock': nextStock})
        .eq('id', transaction.inventoryId)
        .eq('workshop_id', transaction.workshopId);
    return StockTransactionModel.fromJson(row);
  }

  /// Riwayat transaksi stok (terbaru dulu).
  Future<List<StockTransactionModel>> listTransactions(
    String workshopId, {
    int? limit,
  }) async {
    final client = _client;
    if (client == null) return const <StockTransactionModel>[];
    var query = client
        .from('stock_transactions')
        .select()
        .eq('workshop_id', workshopId)
        .order('created_at', ascending: false);
    if (limit != null) {
      query = query.limit(limit);
    }
    final rows = await query;
    return rows.map(StockTransactionModel.fromJson).toList();
  }

  /// Hapus transaksi stok dan kembalikan delta stok ke `inventory_items.stock`
  /// secara aman agar saldo barang tetap konsisten.
  Future<void> deleteTransaction(StockTransactionModel tx) async {
    final client = _client;
    if (client == null) {
      throw Exception('Supabase belum terkonfigurasi (offline).');
    }
    final current = await client
        .from('inventory_items')
        .select('stock')
        .eq('id', tx.inventoryId)
        .eq('workshop_id', tx.workshopId)
        .maybeSingle();
    if (current != null) {
      final currentStock = (current['stock'] as num?)?.toInt() ?? 0;
      final revertedStock = currentStock - tx.signedQuantity;
      if (!isValidDeltaResult(revertedStock)) {
        throw Exception('Penghapusan akan membuat stok menjadi negatif.');
      }
      await client
          .from('inventory_items')
          .update({'stock': revertedStock})
          .eq('id', tx.inventoryId)
          .eq('workshop_id', tx.workshopId);
    }
    await client
        .from('stock_transactions')
        .delete()
        .eq('id', tx.id)
        .eq('workshop_id', tx.workshopId);
  }
}
