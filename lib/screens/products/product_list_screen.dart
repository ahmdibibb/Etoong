import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../config/app_theme.dart' show formatCurrency;
import '../../config/luxury_theme.dart';
import '../../providers/product_provider.dart';

class ProductListScreen extends ConsumerStatefulWidget {
  const ProductListScreen({super.key});

  @override
  ConsumerState<ProductListScreen> createState() => _ProductListScreenState();
}

class _ProductListScreenState extends ConsumerState<ProductListScreen> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final productsAsync = ref.watch(productsProvider);
    final selectedCategory = ref.watch(selectedCategoryNotifierProvider);

    return Scaffold(
      backgroundColor: LuxTheme.bg,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Produk',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          color: LuxTheme.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      productsAsync.when(
                        data: (products) => Text(
                          '${products.length} menu tersedia',
                          style: const TextStyle(
                            fontSize: 13,
                            color: LuxTheme.textSecondary,
                          ),
                        ),
                        loading: () => const Text(
                          'Memuat...',
                          style: TextStyle(
                              fontSize: 13, color: LuxTheme.textSecondary),
                        ),
                        error: (_, __) => const SizedBox(),
                      ),
                    ],
                  ),
                  GestureDetector(
                    onTap: () => context.push('/products/create'),
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: const BoxDecoration(
                        color: LuxTheme.goldBase,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.add,
                          color: Colors.white, size: 22),
                    ),
                  ),
                ],
              ),
            ),

            // Search
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
              child: TextField(
                controller: _searchController,
                onChanged: (value) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Cari produk...',
                  prefixIcon: const Icon(Icons.search,
                      size: 20, color: LuxTheme.textSecondary),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close, size: 20, color: LuxTheme.textSecondary),
                          onPressed: () {
                            _searchController.clear();
                            setState(() {});
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: Colors.transparent,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: LuxTheme.goldBase.withValues(alpha: 0.5)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: LuxTheme.goldBase.withValues(alpha: 0.5)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: LuxTheme.goldBase, width: 1.5),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  hintStyle: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    color: LuxTheme.textSecondary,
                  ),
                ),
              ),
            ),

            // ─── Category Tabs ───
            SizedBox(
              height: 48,
              width: double.infinity,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    Expanded(
                      child: _categoryTab(
                        'Semua',
                        selectedCategory == null,
                        () => ref.read(selectedCategoryNotifierProvider.notifier).select(null),
                      ),
                    ),
                    Expanded(
                      child: _categoryTab(
                        'Minuman',
                        selectedCategory == 'Minuman',
                        () => ref.read(selectedCategoryNotifierProvider.notifier).select('Minuman'),
                      ),
                    ),
                    Expanded(
                      child: _categoryTab(
                        'Makanan',
                        selectedCategory == 'Makanan',
                        () => ref.read(selectedCategoryNotifierProvider.notifier).select('Makanan'),
                      ),
                    ),
                    Expanded(
                      child: _categoryTab(
                        'Snack',
                        selectedCategory == 'Snack',
                        () => ref.read(selectedCategoryNotifierProvider.notifier).select('Snack'),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Product list
            Expanded(
              child: productsAsync.when(
                data: (products) {
                  var filteredProducts = products;
                  if (selectedCategory != null) {
                    filteredProducts = filteredProducts.where((p) => p.category == selectedCategory).toList();
                  }

                  final searchQuery = _searchController.text.toLowerCase();
                  if (searchQuery.isNotEmpty) {
                    filteredProducts = filteredProducts.where((p) => p.name.toLowerCase().contains(searchQuery)).toList();
                  }

                  if (filteredProducts.isEmpty) {
                    return Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.search_off_outlined,
                              size: 64, color: LuxTheme.textSecondary),
                          const SizedBox(height: 12),
                          const Text(
                            'Produk tidak ditemukan',
                            style: TextStyle(
                              fontSize: 16,
                              color: LuxTheme.textSecondary,
                            ),
                          ),
                          if (searchQuery.isEmpty) ...[
                            const SizedBox(height: 16),
                            ElevatedButton.icon(
                              onPressed: () =>
                                  context.push('/products/create'),
                              icon: const Icon(Icons.add, size: 18),
                              label: const Text('Tambah Produk'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: LuxTheme.goldBase,
                                foregroundColor: LuxTheme.bgDark,
                              ),
                            ),
                          ]
                        ],
                      ),
                    );
                  }

                  return RefreshIndicator(
                    color: LuxTheme.goldBase,
                    backgroundColor: Colors.white,
                    onRefresh: () async {
                      ref.read(productsProvider.notifier).loadProducts();
                    },
                    child: ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      itemCount: filteredProducts.length,
                      itemBuilder: (context, index) {
                        final product = filteredProducts[index];
                        return Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: LuxTheme.border),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x0A000000), // 4% black shadow
                                blurRadius: 20,
                                offset: Offset(0, 4),
                              ),
                            ],
                          ),
                          child: InkWell(
                            onTap: () => context.push('/products/edit/${product.id}'),
                            borderRadius: BorderRadius.circular(16),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Row(
                                children: [
                                  // Name & category
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          product.name,
                                          style: const TextStyle(
                                            fontFamily: 'Inter',
                                            fontSize: 15,
                                            fontWeight: FontWeight.w600,
                                            color: LuxTheme.textPrimary,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          product.category,
                                          style: const TextStyle(
                                            fontFamily: 'Inter',
                                            fontSize: 13,
                                            color: LuxTheme.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  // Price
                                  Text(
                                    formatCurrency(product.price),
                                    style: const TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      color: LuxTheme.goldBase,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  const Icon(Icons.chevron_right, size: 18, color: LuxTheme.textSecondary),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  );
                },
                loading: () =>
                    const Center(child: CircularProgressIndicator(color: LuxTheme.goldBase)),
                error: (e, _) => Center(child: Text('Error: $e', style: const TextStyle(color: LuxTheme.error))),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _categoryTab(String label, bool isSelected, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.only(top: 8, bottom: 8),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: isSelected ? LuxTheme.goldBase : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 14,
              fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
              color: isSelected ? LuxTheme.goldBase : LuxTheme.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

