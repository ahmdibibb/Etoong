/// Kategori produk per organization (Phase 4 / M2A).
class ProductCategory {
  final String id;
  final String name;
  final bool isActive;
  final int productCount;

  const ProductCategory({
    required this.id,
    required this.name,
    this.isActive = true,
    this.productCount = 0,
  });

  factory ProductCategory.fromJson(Map<String, dynamic> json) {
    return ProductCategory(
      id: json['id'] as String,
      name: json['name'] as String,
      isActive: json['is_active'] as bool? ?? true,
      productCount: (json['product_count'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Jumlah produk aktif dan total per kategori dan outlet dari `list_product_category_usage`.
class ProductCategoryUsage {
  final String? categoryId;
  final String storeId;
  final String storeName;
  final int activeProductCount;
  final int totalProductCount;

  const ProductCategoryUsage({
    required this.categoryId,
    required this.storeId,
    required this.storeName,
    required this.activeProductCount,
    required this.totalProductCount,
  });

  factory ProductCategoryUsage.fromJson(Map<String, dynamic> json) {
    return ProductCategoryUsage(
      categoryId: json['category_id'] as String?,
      storeId: json['store_id'] as String,
      storeName: (json['store_name'] as String?)?.trim() ?? '',
      activeProductCount: (json['active_product_count'] as num?)?.toInt() ?? 0,
      totalProductCount: (json['total_product_count'] as num?)?.toInt() ?? 0,
    );
  }
}
