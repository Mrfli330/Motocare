class InventoryItem {
  final int? id;
  final int ownerId;
  final String itemName;
  final String category;
  final String itemCode;
  final int stock;
  final int minimumStock;
  final int sellingPrice;
  final int buyingPrice;
  final String? description;
  final bool isArchived;
  final String createdAt;
  final String? updatedAt;

  InventoryItem({
    this.id,
    required this.ownerId,
    required this.itemName,
    required this.category,
    required this.itemCode,
    this.stock = 0,
    this.minimumStock = 0,
    this.sellingPrice = 0,
    this.buyingPrice = 0,
    this.description,
    this.isArchived = false,
    required this.createdAt,
    this.updatedAt,
  });
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'owner_id': ownerId,
      'item_name': itemName,
      'category': category,
      'item_code': itemCode,
      'stock': stock,
      'minimum_stock': minimumStock,
      'selling_price': sellingPrice,
      'buying_price': buyingPrice,
      'description': description,
      'is_archived': isArchived ? 1 : 0,
      'created_at': createdAt,
      'updated_at': updatedAt,
    };
  }

  factory InventoryItem.fromMap(Map<String, dynamic> map) {
    return InventoryItem(
      id: map['id'] as int?,
      ownerId: map['owner_id'] as int,
      itemName: map['item_name'] as String,
      category: map['category'] as String,
      itemCode: map['item_code'] as String,
      stock: map['stock'] as int,
      minimumStock: map['minimum_stock'] as int,
      sellingPrice: map['selling_price'] as int,
      buyingPrice: (map['buying_price'] as int?) ?? 0,
      description: map['description'] as String?,
      isArchived: (map['is_archived'] as int?) == 1,
      createdAt: map['created_at'] as String,
      updatedAt: map['updated_at'] as String?,
    );
  }

  InventoryItem copyWith({
    int? id,
    int? ownerId,
    String? itemName,
    String? category,
    String? itemCode,
    int? stock,
    int? minimumStock,
    int? sellingPrice,
    int? buyingPrice,
    String? description,
    bool? isArchived,
    String? createdAt,
    String? updatedAt,
  }) {
    return InventoryItem(
      id: id ?? this.id,
      ownerId: ownerId ?? this.ownerId,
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
}
