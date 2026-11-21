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
