import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/product.dart';
import '../services/product_service.dart';
import '../utils/app_logger.dart';

// Service providers
final productServiceProvider = Provider<ProductService>((ref) => ProductService());

// Products list provider
class ProductsNotifier extends AsyncNotifier<List<Product>> {
  @override
  Future<List<Product>> build() async {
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
      return e.toString();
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
      return e.toString();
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

final productsProvider =
    AsyncNotifierProvider<ProductsNotifier, List<Product>>(
        ProductsNotifier.new);

final productCountProvider = FutureProvider<int>((ref) async {
  final service = ref.watch(productServiceProvider);
  return service.getProductCount();
});

// Category filter notifier
class SelectedCategoryNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void select(String? category) => state = category;
}

final selectedCategoryNotifierProvider =
    NotifierProvider<SelectedCategoryNotifier, String?>(
        SelectedCategoryNotifier.new);

// Search query notifier
class SearchQueryNotifier extends Notifier<String> {
  @override
  String build() => '';

  void update(String query) => state = query;
}

final searchQueryNotifierProvider =
    NotifierProvider<SearchQueryNotifier, String>(
        SearchQueryNotifier.new);

// Filtered products provider
final filteredProductsProvider = Provider<AsyncValue<List<Product>>>((ref) {
  final productsAsync = ref.watch(productsProvider);
  final category = ref.watch(selectedCategoryNotifierProvider);
  final query = ref.watch(searchQueryNotifierProvider).toLowerCase();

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
