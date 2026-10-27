class Product {
  final String id;
  final String name;
  final String category;
  final int price;
  final String? description;
  final String? createdBy;
  final int currentStock;

  /// products.track_stock — apakah produk ini ikut dilacak stoknya.
  /// Hanya berlaku jika toko mengaktifkan `stores.inventory_enabled`.
  final bool trackStock;

  /// products.store_id — pemilik data (tenant). Diisi trigger DB saat insert,
  /// jadi tidak pernah dikirim lewat `toJson()`.
  final String? storeId;
  final DateTime createdAt;
  final DateTime updatedAt;

  const Product({
    required this.id,
    required this.name,
    required this.category,
    required this.price,
    this.description,
    this.createdBy,
    this.currentStock = 0,
    this.trackStock = false,
    this.storeId,
    required this.createdAt,
    required this.updatedAt,
  });

  factory Product.fromJson(Map<String, dynamic> json) {
    return Product(
      id: json['id'] as String,
      name: json['name'] as String,
      category: json['category'] as String,
      price: json['price'] as int,
      description: json['description'] as String?,
      createdBy: json['created_by'] as String?,
      currentStock: (json['current_stock'] as num?)?.toInt() ?? 0,
      trackStock: json['track_stock'] as bool? ?? false,
      storeId: json['store_id'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }

  /// For Supabase inserts (excludes auto-generated fields)
  Map<String, dynamic> toJson() => {
    'name': name,
    'category': category,
    'price': price,
    'description': description,
    'created_by': createdBy,
    'track_stock': trackStock,
  };

  /// For local persistence (includes all fields)
  Map<String, dynamic> toFullJson() => {
    'id': id,
    'store_id': storeId,
    'name': name,
    'category': category,
    'price': price,
    'description': description,
    'created_by': createdBy,
    'current_stock': currentStock,
    'track_stock': trackStock,
    'created_at': createdAt.toIso8601String(),
    'updated_at': updatedAt.toIso8601String(),
  };

  Product copyWith({
    String? id,
    String? name,
    String? category,
    int? price,
    String? description,
    String? createdBy,
    int? currentStock,
    bool? trackStock,
    String? storeId,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Product(
      id: id ?? this.id,
      name: name ?? this.name,
      category: category ?? this.category,
      price: price ?? this.price,
      description: description ?? this.description,
      createdBy: createdBy ?? this.createdBy,
      currentStock: currentStock ?? this.currentStock,
      trackStock: trackStock ?? this.trackStock,
      storeId: storeId ?? this.storeId,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
