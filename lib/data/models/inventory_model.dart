/// Model item inventory bengkel.
///
/// Terhubung ke tabel Supabase `public.inventory_items`.
class InventoryModel {
  final String id;
  final String workshopId;
  final String itemName;
  final String category;
  final String? itemCode;
  final int stock;
  final int minimumStock;
  final int sellingPrice;
  final int buyingPrice;
  final String? description;
  final bool isArchived;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const InventoryModel({
    required this.id,
    required this.workshopId,
    required this.itemName,
    required this.category,
    this.itemCode,
    required this.stock,
    required this.minimumStock,
    required this.sellingPrice,
    required this.buyingPrice,
    this.description,
    required this.isArchived,
    this.createdAt,
    this.updatedAt,
  });

  factory InventoryModel.fromJson(Map<String, dynamic> json) {
    return InventoryModel(
      id: json['id'] as String,
      workshopId: json['workshop_id'] as String,
      itemName: json['item_name'] as String,
      category: json['category'] as String,
      itemCode: json['item_code'] as String?,
      stock: (json['stock'] as num?)?.toInt() ?? 0,
      minimumStock: (json['minimum_stock'] as num?)?.toInt() ?? 0,
      sellingPrice: (json['selling_price'] as num?)?.toInt() ?? 0,
      buyingPrice: (json['buying_price'] as num?)?.toInt() ?? 0,
      description: json['description'] as String?,
      isArchived: json['is_archived'] as bool? ?? false,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'] as String)
          : null,
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'] as String)
          : null,
    );
  }

  Map<String, dynamic> toInsertMap() {
    final map = <String, dynamic>{
      'workshop_id': workshopId,
      'item_name': itemName,
      'category': category,
      'stock': stock,
      'minimum_stock': minimumStock,
      'selling_price': sellingPrice,
      'buying_price': buyingPrice,
      'is_archived': isArchived,
    };
    if (itemCode != null) {
      map['item_code'] = itemCode;
    }
    if (description != null) {
      map['description'] = description;
    }
    return map;
  }

  Map<String, dynamic> toUpdateMap() {
    return {
      'item_name': itemName,
      'category': category,
      'item_code': itemCode,
      'stock': stock,
      'minimum_stock': minimumStock,
      'selling_price': sellingPrice,
      'buying_price': buyingPrice,
      'description': description,
      'is_archived': isArchived,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
  }

  InventoryModel copyWith({
    String? id,
    String? workshopId,
    String? itemName,
    String? category,
    String? itemCode,
    int? stock,
    int? minimumStock,
    int? sellingPrice,
    int? buyingPrice,
    String? description,
    bool? isArchived,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return InventoryModel(
      id: id ?? this.id,
      workshopId: workshopId ?? this.workshopId,
      itemName: itemName ?? this.itemName,
      category: category ?? this.category,
      itemCode: itemCode ?? this.itemCode,
      stock: stock ?? this.stock,
      minimumStock: minimumStock ?? this.minimumStock,
      sellingPrice: sellingPrice ?? this.sellingPrice,
      buyingPrice: buyingPrice ?? this.buyingPrice,
      description: description ?? this.description,
      isArchived: isArchived ?? this.isArchived,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  /// True bila stok di bawah atau sama dengan batas minimum.
  bool get isLowStock => stock <= minimumStock;
}
