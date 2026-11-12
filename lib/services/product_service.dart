import '../config/supabase_config.dart';
import '../config/supabase_tables.dart';
import '../models/product.dart';
import '../models/product_category.dart';
import '../utils/app_logger.dart';

class ProductService {
  final _client = SupabaseConfig.client;

  static const String _selectColumns =
      'id, store_id, name, category, price, description, current_stock, '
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

  /// Delete a product
  Future<void> deleteProduct(String id) async {
    try {
      await _client.from(SupaTables.products).delete().eq('id', id);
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

  /// Kategori produk aktif untuk organization toko aktif.
  ///
  /// RLS `product_categories` memfilter organization; client tidak perlu
  /// mengirim organization_id.
  Future<List<ProductCategory>> fetchCategories() async {
    try {
      final response = await _client
          .from(SupaTables.productCategories)
          .select('id, name, is_active')
          .eq('is_active', true)
          .order('name');

      return (response as List)
          .map(
            (json) => ProductCategory.fromJson(json as Map<String, dynamic>),
          )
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
}
