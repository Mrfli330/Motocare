/// Model transaksi stok SQLite (legacy `inventory`/`stock_transactions`).
///
/// Dipertahankan agar fitur laporan/inventory SQLite lama tetap jalan;
/// fitur online memakai [StockTransactionModel] di bawah.
class StockTransaction {
  final int? id;
  final int inventoryId;
  final int ownerId;
  final String transactionDate;
  final String transactionType;
  final int quantity;
  final String? notes;
  final String? createdAt;

  const StockTransaction({
    this.id,
    required this.inventoryId,
    required this.ownerId,
    required this.transactionDate,
    required this.transactionType,
    required this.quantity,
    this.notes,
    this.createdAt,
  });

  factory StockTransaction.fromMap(Map<String, dynamic> map) {
    return StockTransaction(
      id: map["id"] as int?,
      inventoryId: map["inventory_id"] as int,
      ownerId: map["owner_id"] as int,
      transactionDate: (map["transaction_date"] as String?) ?? '',
      transactionType: map["transaction_type"] as String,
      quantity: map["quantity"] as int,
      notes: map["notes"] as String?,
      createdAt: map["created_at"] as String?,
    );
  }
}

/// Tipe transaksi stok — kode kolom `transaction_type` di
/// `public.stock_transactions` (CHECK: in / out / adjustment).
enum StockTransactionType {
  inFlow('in'),
  outFlow('out'),
  adjustment('adjustment');

  const StockTransactionType(this.code);
  final String code;

  static StockTransactionType fromCode(String code) {
    return StockTransactionType.values.firstWhere(
      (t) => t.code == code,
      orElse: () => StockTransactionType.inFlow,
    );
  }
}

/// Model transaksi stok — tabel Supabase `public.stock_transactions`.
///
/// `quantity` selalu non-negatif untuk `in`/`out`; arah (masuk/keluar)
/// ditentukan oleh `transactionType`. Untuk `adjustment`, `quantity` boleh
/// negatif (koreksi manual).
class StockTransactionModel {
  final String id;
  final String inventoryId;
  final String workshopId;
  final StockTransactionType transactionType;
  final int quantity;
  final DateTime? transactionDate;
  final String? notes;
  final DateTime? createdAt;

  const StockTransactionModel({
    required this.id,
    required this.inventoryId,
    required this.workshopId,
    required this.transactionType,
    required this.quantity,
    this.transactionDate,
    this.notes,
    this.createdAt,
  });

  factory StockTransactionModel.fromJson(Map<String, dynamic> json) {
    return StockTransactionModel(
      id: json['id'] as String,
      inventoryId: json['inventory_id'] as String,
      workshopId: json['workshop_id'] as String,
      transactionType:
          StockTransactionType.fromCode(json['transaction_type'] as String),
      quantity: (json['quantity'] as num?)?.toInt() ?? 0,
      transactionDate: json['transaction_date'] != null
          ? DateTime.tryParse(json['transaction_date'] as String)
          : null,
      notes: json['notes'] as String?,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'] as String)
          : null,
    );
  }

  /// Delta stok: `in` positif, `out` negatif, `adjustment` = quantity (sudah
  /// bertanda).
  int get signedQuantity {
    switch (transactionType) {
      case StockTransactionType.inFlow:
        return quantity;
      case StockTransactionType.outFlow:
        return -quantity;
      case StockTransactionType.adjustment:
        return quantity;
    }
  }

  Map<String, dynamic> toInsertMap() {
    final map = <String, dynamic>{
      'inventory_id': inventoryId,
      'workshop_id': workshopId,
      'transaction_type': transactionType.code,
      'quantity': quantity,
    };
    if (transactionDate != null) {
      map['transaction_date'] = transactionDate!.toIso8601String();
    }
    if (notes != null) {
      map['notes'] = notes;
    }
    return map;
  }
}
