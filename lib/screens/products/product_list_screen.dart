import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../config/route_access_policy.dart';
import 'package:go_router/go_router.dart';
import '../../utils/app_error_message.dart';
import '../../utils/currency_formatter.dart';
import '../../config/app_theme.dart';
import '../../config/permissions.dart';
import '../../models/product.dart';
import '../../providers/product_provider.dart';
import '../../providers/rbac_provider.dart';
import '../../providers/settings_provider.dart';
import '../../utils/responsive.dart';
import '../../widgets/hamburger_button.dart';

class ProductListScreen extends ConsumerStatefulWidget {
  const ProductListScreen({super.key});

  @override
  ConsumerState<ProductListScreen> createState() => _ProductListScreenState();
}

class _ProductListScreenState extends ConsumerState<ProductListScreen> {
  final TextEditingController _searchController = TextEditingController();
  bool _showInactive = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final productsAsync = ref.watch(productsProvider);
    final canManage = canWidget(ref, Perm.productsManage);
    final showInactive = canManage && _showInactive;
    final available = productsAsync.whenData(
      (products) => products
          .where((product) => product.isActive != showInactive)
          .toList(),
    );
    final options = categoryOptions(
      available.value ?? const [],
      ref.watch(productCategoriesProvider).value ?? const [],
    );
    final selection = ref.watch(catalogCategoryProvider);
    final selectedCategory = options.any((option) => option.key == selection)
        ? selection
        : null;

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: NestedScrollView(
          headerSliverBuilder: (_, _) => [
            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
                    child: Row(
                      children: [
                        if (!context.isTablet) ...[
                          const AppHamburgerButton(size: 48),
                          const SizedBox(width: 14),
                        ],
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Produk',
                                style: TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              available.when(
                                data: (products) => Text(
                                  '${products.length} produk ${showInactive ? 'nonaktif' : 'aktif'}',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                                loading: () => const Text(
                                  'Memuat...',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                                error: (_, _) => const SizedBox(),
                              ),
                            ],
                          ),
                        ),
                        if (canWidget(ref, Perm.productsManage))
                          IconButton.filled(
                            tooltip: 'Tambah Produk',
                            style: IconButton.styleFrom(
                              minimumSize: const Size(48, 48),
                              backgroundColor: AppColors.goldBase,
                            ),
                            onPressed: () => context.push('/products/create'),
                            icon: const Icon(
                              Icons.add,
                              color: Colors.white,
                              size: 22,
                            ),
                          ),
                      ],
                    ),
                  ),

                  if (canManage)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          ChoiceChip(
                            label: const Text('Aktif'),
                            selected: !showInactive,
                            onSelected: (_) =>
                                setState(() => _showInactive = false),
                          ),
                          ChoiceChip(
                            label: const Text('Nonaktif'),
                            selected: showInactive,
                            onSelected: (_) =>
                                setState(() => _showInactive = true),
                          ),
                          TextButton(
                            style: TextButton.styleFrom(
                              minimumSize: const Size(48, 48),
                            ),
                            onPressed: () =>
                                context.push(productCategoriesRoute),
                            child: const Text('Kelola kategori'),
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
                        prefixIcon: const Icon(
                          Icons.search,
                          size: 20,
                          color: AppColors.textSecondary,
                        ),
                        suffixIcon: _searchController.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(
                                  Icons.close,
                                  size: 20,
                                  color: AppColors.textSecondary,
                                ),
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
                          borderSide: BorderSide(
                            color: AppColors.goldBase.withValues(alpha: 0.5),
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                            color: AppColors.goldBase.withValues(alpha: 0.5),
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                            color: AppColors.goldBase,
                            width: 1.5,
                          ),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        hintStyle: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 14,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ),

                  // ─── Category Tabs ───
                  SizedBox(
                    height: 48,
                    width: double.infinity,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      children: [
                        _categoryTab(
                          'Semua',
                          selectedCategory == null,
                          () => ref
                              .read(catalogCategoryProvider.notifier)
                              .select(null),
                        ),
                        for (final option in options)
                          Padding(
                            padding: const EdgeInsets.only(left: 24),
                            child: _categoryTab(
                              option.value,
                              selectedCategory == option.key,
                              () => ref
                                  .read(catalogCategoryProvider.notifier)
                                  .select(option.key),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
          body: available.when(
            data: (products) {
              var filteredProducts = products;
              if (selectedCategory != null) {
                filteredProducts = filteredProducts
                    .where((p) => p.categoryKey == selectedCategory)
                    .toList();
              }

              final searchQuery = _searchController.text.toLowerCase();
              if (searchQuery.isNotEmpty) {
                filteredProducts = filteredProducts
                    .where((p) => p.name.toLowerCase().contains(searchQuery))
                    .toList();
              }

              if (filteredProducts.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.search_off_outlined,
                        size: 64,
                        color: AppColors.textSecondary,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        showInactive && searchQuery.isEmpty
                            ? 'Belum ada produk nonaktif.'
                            : 'Produk tidak ditemukan',
                        style: const TextStyle(
                          fontSize: 16,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      if (searchQuery.isEmpty &&
                          canManage &&
                          !showInactive) ...[
                        const SizedBox(height: 16),
                        ElevatedButton.icon(
                          onPressed: () => context.push('/products/create'),
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('Tambah Produk'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.goldBase,
                            foregroundColor: AppColors.bgDark,
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              }

              if (context.isTablet) {
                return RefreshIndicator(
                  color: AppColors.goldBase,
                  backgroundColor: Colors.white,
                  onRefresh: () async {
                    ref.read(productsProvider.notifier).loadProducts();
                  },
                  child: _buildProductGrid(
                    context,
                    filteredProducts,
                    canManage,
                  ),
                );
              }

              return RefreshIndicator(
                color: AppColors.goldBase,
                backgroundColor: Colors.white,
                onRefresh: () async {
                  ref.read(productsProvider.notifier).loadProducts();
                },
                child: ListView.builder(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                  itemCount: filteredProducts.length,
                  itemBuilder: (context, index) {
                    final product = filteredProducts[index];
                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.border),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x0A000000), // 4% black shadow
                            blurRadius: 20,
                            offset: Offset(0, 4),
                          ),
                        ],
                      ),
                      child: InkWell(
                        onTap: canManage
                            ? () => context.push('/products/edit/${product.id}')
                            : null,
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
                                        color: AppColors.textPrimary,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    if (!product.isActive)
                                      const Text('Nonaktif'),
                                    const SizedBox(height: 4),
                                    Text(
                                      product.category,
                                      style: const TextStyle(
                                        fontFamily: 'Inter',
                                        fontSize: 13,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              // Price
                              Flexible(
                                child: Text(
                                  formatCurrency(product.price),
                                  textAlign: TextAlign.end,
                                  style: const TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.goldBase,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              if (canManage)
                                const Icon(
                                  Icons.chevron_right,
                                  size: 18,
                                  color: AppColors.textSecondary,
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              );
            },
            loading: () => const Center(
              child: CircularProgressIndicator(color: AppColors.goldBase),
            ),
            error: (e, _) => Center(
              child: Text(
                userMessage(e),
                style: const TextStyle(color: AppColors.error),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Grid produk untuk tablet: 3 kolom di tablet portrait, 4 kolom di
  /// landscape lebar. Kartu memuat nama, kategori, harga, dan badge stok.
  Widget _buildProductGrid(
    BuildContext context,
    List<Product> products,
    bool canManage,
  ) {
    final inventoryEnabled = ref.watch(settingsProvider).inventoryEnabled;
    final columns = context.isTabletLandscape ? 3 : 2;

    return LayoutBuilder(
      builder: (context, constraints) {
        final count = constraints.maxWidth >= 1100
            ? 4
            : (constraints.maxWidth >= 820 ? 3 : columns);
        return GridView.builder(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: count,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            mainAxisExtent:
                132 +
                (MediaQuery.textScalerOf(context).scale(110) - 110).clamp(
                  0,
                  220,
                ),
          ),
          itemCount: products.length,
          itemBuilder: (context, index) {
            final product = products[index];
            return _ProductGridCard(
              product: product,
              inventoryEnabled: inventoryEnabled,
              onTap: canManage
                  ? () => context.push('/products/edit/${product.id}')
                  : null,
            );
          },
        );
      },
    );
  }

  Widget _categoryTab(String label, bool isSelected, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        constraints: const BoxConstraints(minWidth: 48),
        padding: const EdgeInsets.only(top: 8, bottom: 8),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: isSelected ? AppColors.goldBase : Colors.transparent,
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
              color: isSelected ? AppColors.goldBase : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

/// Kartu produk untuk grid tablet. Badge stok hanya muncul bila toko
/// mengaktifkan inventaris DAN produk melacak stok; produk tanpa pelacakan
/// tidak diberi label stok supaya tidak terbaca sebagai stok nol.
class _ProductGridCard extends StatelessWidget {
  const _ProductGridCard({
    required this.product,
    required this.inventoryEnabled,
    required this.onTap,
  });

  final Product product;
  final bool inventoryEnabled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final showStock =
        inventoryEnabled && product.trackStock && product.isActive;
    final isOut = showStock && product.currentStock <= 0;
    final isLow =
        showStock && product.currentStock > 0 && product.currentStock <= 5;

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                product.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                  height: 1.25,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  _badge(
                    label: product.isActive ? product.category : 'Nonaktif',
                    background: const Color(0xFFF1F5F9),
                    foreground: AppColors.textSecondary,
                  ),
                  if (showStock)
                    _badge(
                      label: isOut
                          ? 'Stok habis'
                          : 'Sisa ${product.currentStock}',
                      background: isOut
                          ? const Color(0xFFFEE2E2)
                          : (isLow
                                ? const Color(0xFFFEF3C7)
                                : const Color(0xFFDCFCE7)),
                      foreground: isOut
                          ? const Color(0xFFB91C1C)
                          : (isLow
                                ? const Color(0xFFB45309)
                                : const Color(0xFF15803D)),
                    ),
                ],
              ),
              const Spacer(),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      formatCurrency(product.price),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppColors.goldBase,
                      ),
                    ),
                  ),
                  if (onTap != null)
                    const Icon(
                      Icons.chevron_right,
                      size: 18,
                      color: AppColors.textSecondary,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _badge({
    required String label,
    required Color background,
    required Color foreground,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: 'Inter',
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          color: foreground,
        ),
      ),
    );
  }
}
