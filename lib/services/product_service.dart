import '../config/supabase_config.dart';
import '../config/supabase_tables.dart';
import '../models/product.dart';

class ProductService {
  final _client = SupabaseConfig.client;

  static const String _selectColumns =
      'id, store_id, name, category, price, description, current_stock, '
      'track_stock, created_by, created_at, updated_at';

  /// Fetch all products of the current store.
  ///
  /// Isolasi tidak lagi dilakukan di client: RLS `products` memakai
  /// `store_id = current_store_id()`, jadi hanya produk toko aktif yang
  /// dikembalikan.
  Future<List<Product>> fetchProducts() async {
    final response = await _client
        .from(SupaTables.products)
        .select(_selectColumns)
        .order('created_at', ascending: false);

    return (response as List)
        .map((json) => Product.fromJson(json as Map<String, dynamic>))
        .toList();
  }

  /// Get total product count
  Future<int> getProductCount() async {
    return await _client.from(SupaTables.products).count();
  }

  /// Create a new product
  Future<Product> createProduct(Map<String, dynamic> data) async {
    final response = await _client
        .from(SupaTables.products)
        .insert(data)
        .select()
        .single();
    return Product.fromJson(response);
  }

  /// Update a product
  Future<Product> updateProduct(String id, Map<String, dynamic> data) async {
    final response = await _client
        .from(SupaTables.products)
        .update(data)
        .eq('id', id)
        .select()
        .single();
    return Product.fromJson(response);
  }

  /// Delete a product
  Future<void> deleteProduct(String id) async {
    await _client.from(SupaTables.products).delete().eq('id', id);
  }
}
