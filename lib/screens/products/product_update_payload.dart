import '../../models/product.dart';

/// Payload update produk dari field yang berubah saja.
///
/// `price` yang tidak berubah sengaja tidak dikirim supaya trigger server tidak
/// membaca update atribut biasa sebagai percobaan perubahan harga.
Map<String, dynamic> buildProductUpdatePayload(
  Product existing,
  Map<String, dynamic> candidate,
) {
  final current = <String, dynamic>{
    'name': existing.name,
    'category': existing.category,
    'category_id': existing.categoryId,
    'price': existing.price,
    'description': existing.description,
    'track_stock': existing.trackStock,
    'sku': existing.sku,
    'barcode': existing.barcode,
    'unit': existing.unit,
    'purchase_price': existing.purchasePrice,
    'is_service': existing.isService,
    'min_stock': existing.minStock,
    'is_active': existing.isActive,
  };

  final sameCategorySelection =
      existing.categoryId != null &&
      candidate['category_id'] == existing.categoryId;
  return {
    for (final entry in candidate.entries)
      if (entry.key != 'created_by' &&
          !(entry.key == 'category' && sameCategorySelection) &&
          (!current.containsKey(entry.key) ||
              current[entry.key] != entry.value))
        entry.key: entry.value,
  };
}
