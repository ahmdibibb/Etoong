class Product {
  final String id;
  final String name;
  final String category;
  final String? categoryId;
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

  // ── Metadata Phase 2 ──

  /// SKU internal toko (unik per toko bila diisi).
  final String? sku;

  /// Barcode untuk pemindaian di POS (unik per toko bila diisi).
  final String? barcode;

  /// Satuan: pcs, kg, liter, dst.
  final String unit;

  /// Harga beli terakhir (nullable — diisi manual atau dari penerimaan barang).
  final int? purchasePrice;

  /// Produk jasa tidak pernah menyentuh stok.
  final bool isService;

  /// Ambang peringatan stok menipis.
  final int minStock;

  final String? imageUrl;
  final bool isActive;

  const Product({
    required this.id,
    required this.name,
    required this.category,
    this.categoryId,
    required this.price,
    this.description,
    this.createdBy,
    this.currentStock = 0,
    this.trackStock = false,
    this.storeId,
    required this.createdAt,
    required this.updatedAt,
    this.sku,
    this.barcode,
    this.unit = 'pcs',
    this.purchasePrice,
    this.isService = false,
    this.minStock = 0,
    this.imageUrl,
    this.isActive = true,
  });

  factory Product.fromJson(Map<String, dynamic> json) {
    return Product(
      id: json['id'] as String,
      name: json['name'] as String,
      category: json['category'] as String,
      categoryId: json['category_id'] as String?,
      price: json['price'] as int,
      description: json['description'] as String?,
      createdBy: json['created_by'] as String?,
      currentStock: (json['current_stock'] as num?)?.toInt() ?? 0,
      trackStock: json['track_stock'] as bool? ?? false,
      storeId: json['store_id'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
      sku: json['sku'] as String?,
      barcode: json['barcode'] as String?,
      unit: (json['unit'] as String?)?.trim().isNotEmpty == true
          ? (json['unit'] as String).trim()
          : 'pcs',
      purchasePrice: (json['purchase_price'] as num?)?.toInt(),
      isService: json['is_service'] as bool? ?? false,
      minStock: (json['min_stock'] as num?)?.toInt() ?? 0,
      imageUrl: json['image_url'] as String?,
      isActive: json['is_active'] as bool? ?? true,
    );
  }

  /// For Supabase inserts/updates (excludes auto-generated fields).
  ///
  /// `current_stock` SENGAJA tidak dikirim: kolom itu hanya boleh diubah
  /// lewat ledger stok (`apply_stock_movement`), dan trigger DB menolak
  /// UPDATE langsung dari client.
  Map<String, dynamic> toJson() => {
    'name': name,
    'category': category,
    'price': price,
    'description': description,
    'created_by': createdBy,
    'track_stock': trackStock,
    'sku': _nullIfBlank(sku),
    'barcode': _nullIfBlank(barcode),
    'unit': unit.trim().isEmpty ? 'pcs' : unit.trim(),
    'purchase_price': purchasePrice,
    'is_service': isService,
    'min_stock': minStock,
    'image_url': _nullIfBlank(imageUrl),
    'is_active': isActive,
  };

  static String? _nullIfBlank(String? value) {
    final trimmed = value?.trim() ?? '';
    return trimmed.isEmpty ? null : trimmed;
  }

  /// For local persistence (includes all fields)
  Map<String, dynamic> toFullJson() => {
    'id': id,
    'store_id': storeId,
    'name': name,
    'category': category,
    if (categoryId != null) 'category_id': categoryId,
    'price': price,
    'description': description,
    'created_by': createdBy,
    'current_stock': currentStock,
    'track_stock': trackStock,
    'created_at': createdAt.toIso8601String(),
    'updated_at': updatedAt.toIso8601String(),
    'sku': sku,
    'barcode': barcode,
    'unit': unit,
    'purchase_price': purchasePrice,
    'is_service': isService,
    'min_stock': minStock,
    'image_url': imageUrl,
    'is_active': isActive,
  };

  Product copyWith({
    String? id,
    String? name,
    String? category,
    String? categoryId,
    int? price,
    String? description,
    String? createdBy,
    int? currentStock,
    bool? trackStock,
    String? storeId,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? sku,
    String? barcode,
    String? unit,
    int? purchasePrice,
    bool? isService,
    int? minStock,
    String? imageUrl,
    bool? isActive,
  }) {
    return Product(
      id: id ?? this.id,
      name: name ?? this.name,
      category: category ?? this.category,
      categoryId: categoryId ?? this.categoryId,
      price: price ?? this.price,
      description: description ?? this.description,
      createdBy: createdBy ?? this.createdBy,
      currentStock: currentStock ?? this.currentStock,
      trackStock: trackStock ?? this.trackStock,
      storeId: storeId ?? this.storeId,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      sku: sku ?? this.sku,
      barcode: barcode ?? this.barcode,
      unit: unit ?? this.unit,
      purchasePrice: purchasePrice ?? this.purchasePrice,
      isService: isService ?? this.isService,
      minStock: minStock ?? this.minStock,
      imageUrl: imageUrl ?? this.imageUrl,
      isActive: isActive ?? this.isActive,
    );
  }

  /// Produk dianggap melacak stok bila `track_stock` aktif dan bukan jasa.
  bool get tracksInventory => trackStock && !isService;

  String get categoryKey =>
      categoryId == null ? 'name:$category' : 'id:$categoryId';

  /// Stok menipis (hanya relevan untuk produk yang dilacak).
  bool get isLowStock =>
      isActive && tracksInventory && currentStock <= minStock;

  /// Margin per unit bila harga beli diketahui.
  int? get margin => purchasePrice == null ? null : price - purchasePrice!;
}
