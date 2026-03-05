import '../config/supabase_config.dart';
import '../models/product.dart';

class ProductService {
  final _client = SupabaseConfig.client;

  /// Fetch all products, ordered by created_at desc
  Future<List<Product>> fetchProducts() async {
    final response = await _client
        .from('products')
        .select('id, name, category, price, description, created_by, created_at, updated_at')
        .order('created_at', ascending: false);

    return (response as List)
        .map((json) => Product.fromJson(json as Map<String, dynamic>))
        .toList();
  }

  /// Get total product count
  Future<int> getProductCount() async {
    return await _client.from('products').count();
  }

  /// Fetch products by category
  Future<List<Product>> fetchProductsByCategory(String category) async {
    final response = await _client
        .from('products')
        .select('id, name, category, price, description, created_by, created_at, updated_at')
        .eq('category', category)
        .order('created_at', ascending: false);

    return (response as List)
        .map((json) => Product.fromJson(json as Map<String, dynamic>))
        .toList();
  }

  /// Create a new product
  Future<Product> createProduct(Map<String, dynamic> data) async {
    final response =
        await _client.from('products').insert(data).select().single();
    return Product.fromJson(response);
  }

  /// Update a product
  Future<Product> updateProduct(String id, Map<String, dynamic> data) async {
    final response = await _client
        .from('products')
        .update(data)
        .eq('id', id)
        .select()
        .single();
    return Product.fromJson(response);
  }

  /// Delete a product
  Future<void> deleteProduct(String id) async {
    await _client.from('products').delete().eq('id', id);
  }
}
