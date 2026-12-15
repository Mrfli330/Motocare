import 'package:motocare/data/models/inventory_item_model.dart';
import 'package:motocare/data/models/inventory_model.dart';
import 'package:motocare/data/models/stock_transaction_model.dart';
import 'package:motocare/data/repositories/supabase_inventory_repository.dart';
import 'package:motocare/features/workshops/workshop_map_service.dart';
import 'package:motocare/services/mode_service.dart';
import 'package:motocare/services/supabase_service.dart';

/// Hasil resolusi sumber data inventaris Owner (online Supabase bila tersedia,
/// atau `null` jika harus fallback ke SQLite lokal).
class OwnerOnlineInventoryBundle {
  final String ownerAuthId;
  final String workshopId;
  final List<InventoryModel> onlineItems;
  final List<StockTransactionModel> onlineTransactions;
  final List<InventoryItem> mappedItems;
  final List<StockTransaction> mappedTransactions;

  const OwnerOnlineInventoryBundle({
    required this.ownerAuthId,
    required this.workshopId,
    required this.onlineItems,
    required this.onlineTransactions,
    required this.mappedItems,
    required this.mappedTransactions,
  });
}

/// Adapter untuk menyatukan data inventaris & transaksi Owner ke Supabase
/// agar Dashboard Owner, Transaksi Stok, dan Laporan Bengkel tetap sinkron
/// dengan `InventoryListOnlineScreen`.
class OwnerInventoryAdapter {
  OwnerInventoryAdapter._();

  /// Mendapatkan ID pengguna Supabase Auth yang aktif (via sesi Supabase
  /// langsung terlebih dahulu, lalu fallback ke ModeService).
  static Future<String?> resolveOnlineOwnerId() async {
    final live = SupabaseService.instance?.client.auth.currentUser?.id;
    if (live != null && live.isNotEmpty) return live;
    final stored = await ModeService.instance.getOnlineUserId();
    if (stored != null && stored.isNotEmpty) return stored;
    return null;
  }

  /// Memuat data inventaris dan transaksi dari Supabase jika mode online aktif
  /// dan Owner sudah memiliki profil bengkel. Mengembalikan `null` bila offline
  /// atau bengkel belum dibuat sehingga pemanggil dapat fallback ke SQLite.
  static Future<OwnerOnlineInventoryBundle?> loadOnlineBundle({
    int fallbackOwnerId = 0,
    SupabaseInventoryRepository? repository,
  }) async {
    final repo = repository ?? SupabaseInventoryRepository();
    if (!repo.isOnline) return null;

    final ownerAuthId = await resolveOnlineOwnerId();
    if (ownerAuthId == null || ownerAuthId.isEmpty) return null;

    final workshop = await WorkshopMapService(null).getOwnWorkshop(ownerAuthId);
    if (workshop == null) return null;

    final onlineItems = await repo.listForWorkshop(workshop.id);
    final onlineTransactions = await repo.listTransactions(workshop.id);

    final idIndexMap = <String, int>{};
    final mappedItems = <InventoryItem>[];
    for (var i = 0; i < onlineItems.length; i++) {
      final item = onlineItems[i];
      final syntheticId = i + 1;
      idIndexMap[item.id] = syntheticId;
      mappedItems.add(
        toLegacyItem(
          item,
          syntheticId: syntheticId,
          ownerId: fallbackOwnerId,
        ),
      );
    }

    final mappedTransactions = onlineTransactions.map((tx) {
      final syntheticInvId =
          idIndexMap[tx.inventoryId] ?? tx.inventoryId.hashCode;
      return toLegacyTransaction(
        tx,
        syntheticInventoryId: syntheticInvId,
        ownerId: fallbackOwnerId,
      );
    }).toList();

    return OwnerOnlineInventoryBundle(
      ownerAuthId: ownerAuthId,
      workshopId: workshop.id,
      onlineItems: onlineItems,
      onlineTransactions: onlineTransactions,
      mappedItems: mappedItems,
      mappedTransactions: mappedTransactions,
    );
  }

  static InventoryItem toLegacyItem(
    InventoryModel item, {
    required int syntheticId,
    required int ownerId,
  }) {
    return InventoryItem(
      id: syntheticId,
      ownerId: ownerId,
      itemName: item.itemName,
      category: item.category,
      itemCode: item.itemCode ?? '',
      stock: item.stock,
      minimumStock: item.minimumStock,
      sellingPrice: item.sellingPrice,
      buyingPrice: item.buyingPrice,
      description: item.description,
      isArchived: item.isArchived,
      createdAt: (item.createdAt ?? DateTime.now()).toIso8601String(),
      updatedAt: item.updatedAt?.toIso8601String(),
    );
  }

  static StockTransaction toLegacyTransaction(
    StockTransactionModel tx, {
    required int syntheticInventoryId,
    required int ownerId,
    int? syntheticId,
  }) {
    final typeCode = switch (tx.transactionType) {
      StockTransactionType.inFlow => 'IN',
      StockTransactionType.outFlow => 'OUT',
      StockTransactionType.adjustment => 'ADJUSTMENT',
    };
    final txDate = (tx.transactionDate ?? tx.createdAt ?? DateTime.now())
        .toLocal()
        .toIso8601String()
        .split('T')
        .first;
    return StockTransaction(
      id: syntheticId,
      inventoryId: syntheticInventoryId,
      ownerId: ownerId,
      transactionDate: txDate,
      transactionType: typeCode,
      quantity: tx.quantity,
      notes: tx.notes,
      createdAt: tx.createdAt?.toIso8601String(),
    );
  }
}
