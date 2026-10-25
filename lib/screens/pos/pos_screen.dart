import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../utils/currency_formatter.dart';
import '../../config/luxury_theme.dart';
import '../../config/app_constants.dart';
import '../../providers/product_provider.dart';
import '../../providers/cart_provider.dart';

import '../../providers/saved_order_provider.dart';
import '../../widgets/hamburger_button.dart';
import '../../widgets/app_drawer.dart';
import 'widgets/product_card.dart';
import 'widgets/saved_orders_sheet.dart';

class PosScreen extends ConsumerStatefulWidget {
  const PosScreen({super.key});

  @override
  ConsumerState<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends ConsumerState<PosScreen> {
  late final TextEditingController _searchController;

  @override
  void initState() {
    super.initState();
    // Sinkronkan text awal dengan state global jika sebelumnya pengguna mencari sesuatu lalu pindah screen
    final initialQuery = ref.read(posSearchQueryProvider);
    _searchController = TextEditingController(text: initialQuery);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filteredProducts = ref.watch(filteredProductsProvider);
    final selectedCategory = ref.watch(posCategoryProvider);
    final cart = ref.watch(cartProvider);
    final cartItemCount = ref.watch(cartItemCountProvider);
    final cartTotal = ref.watch(cartTotalProvider);
    final savedOrders = ref.watch(savedOrdersProvider);

    return Scaffold(
      backgroundColor: AppColors.bg,
      drawer: const AppDrawer(),
      body: SafeArea(
        child: Column(
          children: [
            // ─── Header Section ───
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Row(
                children: [
                  const AppHamburgerButton(),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      onChanged: (value) {
                        ref.read(posSearchQueryProvider.notifier).update(value);
                        setState(() {}); // Untuk memicu rebuild ikon clear
                      },
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 14,
                        color: AppColors.textPrimary,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Cari menu...',
                        suffixIcon: Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: _searchController.text.isNotEmpty
                              ? IconButton(
                                  icon: Icon(
                                    Icons.close,
                                    size: 20,
                                    color: AppColors.goldBase.withValues(
                                      alpha: 0.7,
                                    ),
                                  ),
                                  onPressed: () {
                                    _searchController.clear();
                                    ref
                                        .read(posSearchQueryProvider.notifier)
                                        .update('');
                                    setState(() {});
                                  },
                                )
                              : Icon(
                                  Icons.search,
                                  size: 20,
                                  color: AppColors.goldBase.withValues(
                                    alpha: 0.7,
                                  ),
                                ),
                        ),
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
                        hintStyle: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 14,
                          color: AppColors.textSecondary.withValues(alpha: 0.8),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  // Saved orders button
                  GestureDetector(
                    onTap: () {
                      if (savedOrders.isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Belum ada pesanan tersimpan'),
                            duration: Duration(seconds: 2),
                          ),
                        );
                        return;
                      }
                      SavedOrdersSheet.show(context);
                    },
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: savedOrders.isNotEmpty
                            ? AppColors.goldBase.withValues(alpha: 0.15)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: savedOrders.isNotEmpty
                              ? AppColors.goldBase
                              : AppColors.goldBase.withValues(alpha: 0.5),
                        ),
                      ),
                      child: Badge(
                        isLabelVisible: savedOrders.isNotEmpty,
                        label: Text('${savedOrders.length}'),
                        backgroundColor: AppColors.goldBase,
                        textColor: AppColors.bgDark,
                        child: Icon(
                          Icons.bookmark_outline,
                          color: savedOrders.isNotEmpty
                              ? AppColors.goldBase
                              : AppColors.goldBase.withValues(alpha: 0.7),
                          size: 20,
                        ),
                      ),
                    ),
                  ),
                ],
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
                        () =>
                            ref.read(posCategoryProvider.notifier).select(null),
                      ),
                    ),
                    Expanded(
                      child: _categoryTab(
                        AppCategories.minuman,
                        selectedCategory == AppCategories.minuman,
                        () => ref
                            .read(posCategoryProvider.notifier)
                            .select(AppCategories.minuman),
                      ),
                    ),
                    Expanded(
                      child: _categoryTab(
                        AppCategories.makanan,
                        selectedCategory == AppCategories.makanan,
                        () => ref
                            .read(posCategoryProvider.notifier)
                            .select(AppCategories.makanan),
                      ),
                    ),
                    Expanded(
                      child: _categoryTab(
                        AppCategories.snack,
                        selectedCategory == AppCategories.snack,
                        () => ref
                            .read(posCategoryProvider.notifier)
                            .select(AppCategories.snack),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 8),

            // ─── Products Grid ───
            Expanded(
              child: filteredProducts.when(
                data: (products) {
                  if (products.isEmpty) {
                    return const Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.inventory_2_outlined,
                            size: 64,
                            color: AppColors.textSecondary,
                          ),
                          SizedBox(height: 12),
                          Text(
                            'Tidak ada produk',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              color: AppColors.textSecondary,
                              fontSize: 16,
                            ),
                          ),
                        ],
                      ),
                    );
                  }

                  return LayoutBuilder(
                    builder: (context, constraints) {
                      int crossAxisCount = 2;
                      if (constraints.maxWidth > 900) {
                        crossAxisCount = 4;
                      } else if (constraints.maxWidth > 600) {
                        crossAxisCount = 3;
                      }

                      return GridView.builder(
                        padding: EdgeInsets.fromLTRB(
                          20,
                          8,
                          20,
                          cart.isNotEmpty ? 100 : 20,
                        ),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: crossAxisCount,
                          crossAxisSpacing: 16,
                          mainAxisSpacing: 16,
                          mainAxisExtent:
                              125, // Increased for vertically stacked button
                        ),
                        itemCount: products.length,
                        itemBuilder: (context, index) {
                          final product = products[index];
                          // Listen specifically to this item's cart quantity
                          final cartState = ref.watch(cartProvider);
                          final cartItem = cartState.where(
                            (item) => item.product.id == product.id,
                          );
                          final qty = cartItem.isNotEmpty
                              ? cartItem.first.quantity
                              : 0;

                          return ProductCard(
                            product: product,
                            quantity: qty,
                            onAdd: () => ref
                                .read(cartProvider.notifier)
                                .addItem(product),
                            onRemove: () => ref
                                .read(cartProvider.notifier)
                                .removeItem(product),
                          );
                        },
                      );
                    },
                  );
                },
                loading: () => const Center(
                  child: CircularProgressIndicator(color: AppColors.goldBase),
                ),
                error: (e, _) => Center(
                  child: Text(
                    'Error: $e',
                    style: const TextStyle(color: AppColors.error),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),

      // ─── Floating Cart Bar ───
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: cart.isNotEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: GestureDetector(
                onTap: () => _showCart(context),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.goldBase,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.5),
                        blurRadius: 20,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppColors.bgDark.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.shopping_cart,
                          color: AppColors.bgDark,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '$cartItemCount item',
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppColors.bgDark,
                              ),
                            ),
                            Text(
                              formatCurrency(cartTotal),
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: AppColors.bgDark,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.bgDark,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Bayar',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                color: AppColors.goldBase,
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                                letterSpacing: 0.5,
                              ),
                            ),
                            const SizedBox(width: 6),
                            const Icon(
                              Icons.arrow_forward,
                              color: AppColors.goldBase,
                              size: 16,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
          : null,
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
              fontSize: 16,
              fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
              color: isSelected ? AppColors.goldBase : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  void _showCart(BuildContext context) {
    context.push('/cart');
  }
}
