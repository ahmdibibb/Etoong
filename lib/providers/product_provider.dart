import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/product.dart';
import '../models/product_category.dart';
import '../services/product_service.dart';
import '../utils/app_error_message.dart';
import '../utils/app_logger.dart';
import 'auth_epoch_provider.dart';

// Service providers
final productServiceProvider = Provider<ProductService>(
  (ref) => ProductService(),
);

// Products list provider
class ProductsNotifier extends AsyncNotifier<List<Product>> {
  @override
  Future<List<Product>> build() async {
    ref.watch(authEpochProvider);
    final service = ref.watch(productServiceProvider);
    return service.fetchProducts();
  }

  Future<void> loadProducts() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final service = ref.read(productServiceProvider);
      return service.fetchProducts();
    });
  }

  Future<String?> createProduct(Map<String, dynamic> data) async {
    try {
      final service = ref.read(productServiceProvider);
      await service.createProduct(data);
      ref.invalidateSelf();
      return null;
    } catch (e) {
      AppLogger.error('Error creating product: $e', tag: 'ProductProvider');
      return userMessage(e);
    }
  }

  Future<String?> updateProduct(String id, Map<String, dynamic> data) async {
    try {
      final service = ref.read(productServiceProvider);
      await service.updateProduct(id, data);
      ref.invalidateSelf();
      return null;
    } catch (e) {
      AppLogger.error('Error updating product: $e', tag: 'ProductProvider');
      return userMessage(e);
    }
  }

  Future<bool> deleteProduct(String id) async {
    try {
      final service = ref.read(productServiceProvider);
      await service.deleteProduct(id);
      ref.invalidateSelf();
      return true;
    } catch (e) {
      AppLogger.error('Error deleting product: $e', tag: 'ProductProvider');
      return false;
    }
  }
}

final productsProvider = AsyncNotifierProvider<ProductsNotifier, List<Product>>(
  ProductsNotifier.new,
);

/// Jumlah produk diturunkan langsung dari productsProvider secara reaktif.
/// Tidak ada query count terpisah dan bebas dari circular dependency.
final productCountProvider = Provider<AsyncValue<int>>((ref) {
  return ref.watch(productsProvider).whenData((products) => products.length);
});

/// Kategori produk organization aktif. Dipakai filter POS, tab katalog, dan
/// saran kategori pada form produk.
class ProductCategoriesNotifier
    extends AsyncNotifier<List<ProductCategory>> {
  @override
  Future<List<ProductCategory>> build() async {
    ref.watch(authEpochProvider);
    return ref.watch(productServiceProvider).fetchCategories();
  }
}

final productCategoriesProvider =
    AsyncNotifierProvider<ProductCategoriesNotifier, List<ProductCategory>>(
      ProductCategoriesNotifier.new,
    );

class PosCategoryNotifier extends Notifier<String?> {
  @override
  String? build() {
    ref.watch(authEpochProvider);
    return null;
  }

  void select(String? category) => state = category;
}

class CatalogCategoryNotifier extends Notifier<String?> {
  @override
  String? build() {
    ref.watch(authEpochProvider);
    return null;
  }

  void select(String? category) => state = category;
}

final posCategoryProvider = NotifierProvider<PosCategoryNotifier, String?>(
  PosCategoryNotifier.new,
);

final catalogCategoryProvider =
    NotifierProvider<CatalogCategoryNotifier, String?>(
      CatalogCategoryNotifier.new,
    );

class SearchQueryNotifier extends Notifier<String> {
  @override
  String build() {
    ref.watch(authEpochProvider);
    return '';
  }

  void update(String query) => state = query;
}

final posSearchQueryProvider = NotifierProvider<SearchQueryNotifier, String>(
  SearchQueryNotifier.new,
);

final filteredProductsProvider = Provider<AsyncValue<List<Product>>>((ref) {
  final productsAsync = ref.watch(productsProvider);
  final category = ref.watch(posCategoryProvider);
  final query = ref.watch(posSearchQueryProvider).toLowerCase();

  return productsAsync.whenData((products) {
    var filtered = products;

    if (category != null && category.isNotEmpty) {
      filtered = filtered.where((p) => p.category == category).toList();
    }

    if (query.isNotEmpty) {
      filtered = filtered
          .where((p) => p.name.toLowerCase().contains(query))
          .toList();
    }

    return filtered;
  });
});
