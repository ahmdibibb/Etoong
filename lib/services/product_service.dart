import '../config/supabase_config.dart';
import '../config/supabase_tables.dart';
import '../models/product.dart';
import '../models/product_category.dart';
import '../utils/app_logger.dart';

class ProductService {
  final _client = SupabaseConfig.client;

  static const String _selectColumns =
      'id, store_id, name, category, category_id, price, description, current_stock, '
      'track_stock, created_by, created_at, updated_at, sku, barcode, unit, '
      'purchase_price, is_service, min_stock, image_url, is_active';

  /// Fetch all products of the current store.
  ///
  /// Isolasi tidak lagi dilakukan di client: RLS `products` memakai
  /// `store_id = current_store_id()`, jadi hanya produk toko aktif yang
  /// dikembalikan.
  Future<List<Product>> fetchProducts() async {
    try {
      final response = await _client
          .from(SupaTables.products)
          .select(_selectColumns)
          .order('created_at', ascending: false);

      return (response as List)
          .map((json) => Product.fromJson(json as Map<String, dynamic>))
          .toList();
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error fetching products',
        tag: 'ProductService',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Create a new product
  Future<Product> createProduct(Map<String, dynamic> data) async {
    try {
      final response = await _client
          .from(SupaTables.products)
          .insert(data)
          .select(_selectColumns)
          .single();
      return Product.fromJson(response);
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error creating product',
        tag: 'ProductService',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Update a product
  Future<Product> updateProduct(String id, Map<String, dynamic> data) async {
    try {
      final response = await _client
          .from(SupaTables.products)
          .update(data)
          .eq('id', id)
          .select(_selectColumns)
          .single();
      return Product.fromJson(response);
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error updating product $id',
        tag: 'ProductService',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  Future<void> deleteProduct(String id) async {
    try {
      await _client.rpc('delete_product_v1', params: {'p_product_id': id});
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error deleting product $id',
        tag: 'ProductService',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  Future<List<ProductCategory>> fetchCategories() async {
    try {
      final response = await _client.rpc('list_product_categories_v1');

      return (response as List)
          .map((json) => ProductCategory.fromJson(json as Map<String, dynamic>))
          .toList();
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error fetching product categories',
        tag: 'ProductService',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  Future<void> createCategory(String name) async {
    await _client.rpc('create_product_category_v1', params: {'p_name': name});
  }

  Future<void> renameCategory(String id, String name) async {
    await _client.rpc(
      'rename_product_category_v1',
      params: {'p_category_id': id, 'p_name': name},
    );
  }

  Future<void> setCategoryActive(String id, bool active) async {
    await _client.rpc(
      'set_product_category_active_v1',
      params: {'p_category_id': id, 'p_is_active': active},
    );
  }

  Future<List<ProductCategoryUsage>> fetchCategoryUsage() async {
    final response = await _client.rpc('list_product_category_usage');
    return (response as List)
        .map(
          (json) => ProductCategoryUsage.fromJson(
            Map<String, dynamic>.from(json as Map),
          ),
        )
        .toList();
  }
}
