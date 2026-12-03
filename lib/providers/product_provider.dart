import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/product.dart';
import '../models/product_category.dart';
import '../services/product_service.dart';
import '../utils/app_error_message.dart';
import '../utils/app_logger.dart';
import 'auth_epoch_provider.dart';

final productServiceProvider = Provider<ProductService>(
  (ref) => ProductService(),
);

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
      ref.invalidate(productCategoriesProvider);
      ref.invalidate(productCategoryUsageProvider);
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
      if (data.containsKey('category') || data.containsKey('category_id')) {
        ref.invalidate(productCategoriesProvider);
      }
      return null;
    } catch (e) {
      AppLogger.error('Error updating product: $e', tag: 'ProductProvider');
      return userMessage(e);
    }
  }

  Future<void> deleteProduct(String id) async {
    await ref.read(productServiceProvider).deleteProduct(id);
    ref.invalidateSelf();
    ref.invalidate(productCategoriesProvider);
  }
}

final productsProvider = AsyncNotifierProvider<ProductsNotifier, List<Product>>(
  ProductsNotifier.new,
);

class CheckoutProductRejections extends Notifier<Set<String>> {
  @override
  Set<String> build() {
    ref.watch(authEpochProvider);
    ref.listen(productsProvider, (_, next) {
      final loaded = next.asData?.value;
      if (loaded == null || next.isLoading || state.isEmpty) return;
      final active = {
        for (final product in loaded)
          if (product.isActive) product.id,
      };
      state = state.difference(active);
    });
    return {};
  }

  void markInactive(String id) => state = {...state, id};
}

final checkoutProductRejectionsProvider =
    NotifierProvider<CheckoutProductRejections, Set<String>>(
      CheckoutProductRejections.new,
    );

final activeProductsProvider = Provider.autoDispose<AsyncValue<List<Product>>>((
  ref,
) {
  final rejected = ref.watch(checkoutProductRejectionsProvider);
  return ref
      .watch(productsProvider)
      .whenData(
        (products) => products
            .where(
              (product) => product.isActive && !rejected.contains(product.id),
            )
            .toList(),
      );
});

final inactiveProductIdsProvider = Provider.autoDispose<Set<String>>((ref) {
  final products = ref.watch(productsProvider).value ?? const <Product>[];
  return {
    ...ref.watch(checkoutProductRejectionsProvider),
    for (final product in products)
      if (!product.isActive) product.id,
  };
});

List<MapEntry<String, String>> categoryOptions(
  Iterable<Product> products,
  Iterable<ProductCategory> categories,
) {
  final names = {for (final category in categories) category.id: category.name};
  final options = <String, String>{};
  for (final product in products) {
    options.putIfAbsent(
      product.categoryKey,
      () =>
          names[product.categoryId] ??
          (product.category.isEmpty ? 'Tanpa kategori' : product.category),
    );
  }
  return options.entries.toList()..sort((a, b) => a.value.compareTo(b.value));
}

final productCountProvider = Provider.autoDispose<AsyncValue<int>>((ref) {
  return ref
      .watch(activeProductsProvider)
      .whenData((products) => products.length);
});

class ProductCategoriesNotifier extends AsyncNotifier<List<ProductCategory>> {
  @override
  Future<List<ProductCategory>> build() async {
    ref.watch(authEpochProvider);
    return ref.watch(productServiceProvider).fetchCategories();
  }

  Future<void> createCategory(String name) async {
    await ref.read(productServiceProvider).createCategory(name);
    ref.invalidateSelf();
    ref.invalidate(productCategoryUsageProvider);
  }

  Future<void> renameCategory(String id, String name) async {
    await ref.read(productServiceProvider).renameCategory(id, name);
    ref.invalidateSelf();
    ref.invalidate(productCategoryUsageProvider);
    ref.invalidate(productsProvider);
    ref.read(posCategoryProvider.notifier).select(null);
    ref.read(catalogCategoryProvider.notifier).select(null);
  }

  Future<void> setCategoryActive(String id, bool active) async {
    await ref.read(productServiceProvider).setCategoryActive(id, active);
    ref.invalidateSelf();
    ref.invalidate(productCategoryUsageProvider);
  }
}

final productCategoriesProvider =
    AsyncNotifierProvider<ProductCategoriesNotifier, List<ProductCategory>>(
      ProductCategoriesNotifier.new,
    );

final productCategoryUsageProvider = FutureProvider<List<ProductCategoryUsage>>(
  (ref) async {
    ref.watch(authEpochProvider);
    return ref.watch(productServiceProvider).fetchCategoryUsage();
  },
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

final filteredProductsProvider =
    Provider.autoDispose<AsyncValue<List<Product>>>((ref) {
      final productsAsync = ref.watch(activeProductsProvider);
      final category = ref.watch(posCategoryProvider);
      final query = ref.watch(posSearchQueryProvider).toLowerCase();

      return productsAsync.whenData((products) {
        var filtered = products;

        if (category != null &&
            products.any((product) => product.categoryKey == category)) {
          filtered = filtered.where((p) => p.categoryKey == category).toList();
        }

        if (query.isNotEmpty) {
          filtered = filtered
              .where((p) => p.name.toLowerCase().contains(query))
              .toList();
        }

        return filtered;
      });
    });
