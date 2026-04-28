import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:go_router/go_router.dart';
import '../../config/app_theme.dart' show formatCurrency;
import '../../config/luxury_theme.dart';
import '../../providers/product_provider.dart';
import '../../providers/cart_provider.dart';
import '../../providers/saved_order_provider.dart';
import '../../widgets/product_card.dart';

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
    final initialQuery = ref.read(searchQueryNotifierProvider);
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
    final selectedCategory = ref.watch(selectedCategoryNotifierProvider);
    final cart = ref.watch(cartProvider);
    final cartItemCount = ref.watch(cartItemCountProvider);
    final cartTotal = ref.watch(cartTotalProvider);
    final savedOrders = ref.watch(savedOrdersProvider);

    return Scaffold(
      backgroundColor: LuxTheme.bg,
      body: SafeArea(
        child: Column(
          children: [
            // ─── Header Section ───
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      onChanged: (value) {
                        ref.read(searchQueryNotifierProvider.notifier).update(value);
                        setState(() {}); // Untuk memicu rebuild ikon clear
                      },
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 14,
                        color: LuxTheme.textPrimary,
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
                                    color: LuxTheme.goldBase.withValues(alpha: 0.7),
                                  ),
                                  onPressed: () {
                                    _searchController.clear();
                                    ref.read(searchQueryNotifierProvider.notifier).update('');
                                    setState(() {});
                                  },
                                )
                              : Icon(
                                  Icons.search,
                                  size: 20,
                                  color: LuxTheme.goldBase.withValues(alpha: 0.7),
                                ),
                        ),
                        filled: true,
                        fillColor: Colors.transparent,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                            color: LuxTheme.goldBase.withValues(alpha: 0.5),
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                            color: LuxTheme.goldBase.withValues(alpha: 0.5),
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                            color: LuxTheme.goldBase,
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
                          color: LuxTheme.textSecondary.withValues(alpha: 0.8),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  // Saved orders button
                  GestureDetector(
                    onTap: () => _showSavedOrders(context, ref),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: savedOrders.isNotEmpty
                            ? LuxTheme.goldBase.withValues(alpha: 0.15)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: savedOrders.isNotEmpty
                              ? LuxTheme.goldBase
                              : LuxTheme.goldBase.withValues(alpha: 0.5),
                        ),
                      ),
                      child: Badge(
                        isLabelVisible: savedOrders.isNotEmpty,
                        label: Text('${savedOrders.length}'),
                        backgroundColor: LuxTheme.goldBase,
                        textColor: LuxTheme.bgDark,
                        child: Icon(
                          Icons.bookmark_outline,
                          color: savedOrders.isNotEmpty
                              ? LuxTheme.goldBase
                              : LuxTheme.goldBase.withValues(alpha: 0.7),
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
                        () => ref
                            .read(selectedCategoryNotifierProvider.notifier)
                            .select(null),
                      ),
                    ),
                    Expanded(
                      child: _categoryTab(
                        'Minuman',
                        selectedCategory == 'Minuman',
                        () => ref
                            .read(selectedCategoryNotifierProvider.notifier)
                            .select('Minuman'),
                      ),
                    ),
                    Expanded(
                      child: _categoryTab(
                        'Makanan',
                        selectedCategory == 'Makanan',
                        () => ref
                            .read(selectedCategoryNotifierProvider.notifier)
                            .select('Makanan'),
                      ),
                    ),
                    Expanded(
                      child: _categoryTab(
                        'Snack',
                        selectedCategory == 'Snack',
                        () => ref
                            .read(selectedCategoryNotifierProvider.notifier)
                            .select('Snack'),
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
                          Icon(Icons.inventory_2_outlined,
                              size: 64, color: LuxTheme.textSecondary),
                          SizedBox(height: 12),
                          Text(
                            'Tidak ada produk',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              color: LuxTheme.textSecondary,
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
                            20, 8, 20, cart.isNotEmpty ? 100 : 20),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: crossAxisCount,
                          crossAxisSpacing: 16,
                          mainAxisSpacing: 16,
                          mainAxisExtent: 125, // Increased for vertically stacked button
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
                            onAdd: () => ref.read(cartProvider.notifier).addItem(product),
                            onRemove: () => ref.read(cartProvider.notifier).removeItem(product),
                          );
                        },
                      );
                    },
                  );
                },
                loading: () => const Center(
                  child: CircularProgressIndicator(color: LuxTheme.goldBase),
                ),
                error: (e, _) => Center(
                  child: Text('Error: $e', style: const TextStyle(color: LuxTheme.error)),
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
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                  decoration: BoxDecoration(
                    color: LuxTheme.goldBase,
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
                          color: LuxTheme.bgDark.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.shopping_cart,
                            color: LuxTheme.bgDark, size: 20),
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
                                color: LuxTheme.bgDark,
                              ),
                            ),
                            Text(
                              formatCurrency(cartTotal),
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: LuxTheme.bgDark,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 12),
                        decoration: BoxDecoration(
                          color: LuxTheme.bgDark,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Bayar',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                color: LuxTheme.goldBase,
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                                letterSpacing: 0.5,
                              ),
                            ),
                            const SizedBox(width: 6),
                            const Icon(Icons.arrow_forward,
                                color: LuxTheme.goldBase, size: 16),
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
              fontSize: 16,
              fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
              color: isSelected ? LuxTheme.goldBase : LuxTheme.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  void _showCart(BuildContext context) {
    context.push('/cart');
  }

  void _showSavedOrders(BuildContext context, WidgetRef ref) {
    final savedOrders = ref.read(savedOrdersProvider);
    if (savedOrders.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Belum ada pesanan tersimpan'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      isDismissible: true,
      enableDrag: true,
      useRootNavigator: true,
      barrierColor: Colors.black54,
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.6,
        minChildSize: 0.4,
        maxChildSize: 0.85,
        builder: (_, scrollController) => Container(
          decoration: const BoxDecoration(
            color: LuxTheme.bgDark,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 8),
                child: Container(
                  width: 40, height: 4,
                  decoration: BoxDecoration(
                    color: LuxTheme.borderLight,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                child: Row(
                  children: [
                    const Icon(Icons.bookmark, color: LuxTheme.goldBase, size: 22),
                    const SizedBox(width: 8),
                    Text(
                      'Pesanan Tersimpan',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: LuxTheme.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: LuxTheme.border),
              Expanded(
                child: Consumer(
                  builder: (context, ref, _) {
                    final orders = ref.watch(savedOrdersProvider);
                    if (orders.isEmpty) {
                      return const Center(
                        child: Text('Tidak ada pesanan tersimpan',
                            style: TextStyle(color: LuxTheme.textSecondary)),
                      );
                    }
                    return ListView.separated(
                      controller: scrollController,
                      padding: const EdgeInsets.all(20),
                      itemCount: orders.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 16),
                      itemBuilder: (context, index) {
                        final order = orders[index];
                        final timeAgo = DateTime.now().difference(order.createdAt);
                        String timeLabel;
                        if (timeAgo.inMinutes < 60) {
                          timeLabel = '${timeAgo.inMinutes} menit lalu';
                        } else {
                          timeLabel = DateFormat('HH:mm').format(order.createdAt);
                        }

                        return Container(
                          padding: const EdgeInsets.all(16),
                          decoration: LuxTheme.cardDecoration(),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: LuxTheme.goldBase.withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: const Icon(Icons.table_restaurant, color: LuxTheme.goldBase, size: 20),
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          order.tableName,
                                          style: const TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w600,
                                            color: LuxTheme.textPrimary,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${order.itemCount} item • $timeLabel',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: LuxTheme.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    formatCurrency(order.total),
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: LuxTheme.goldBase,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              // Item summary (up to 3 items)
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: LuxTheme.surfaceLight.withValues(alpha: 0.5),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    for (int i = 0; i < (order.items.length > 3 ? 3 : order.items.length); i++)
                                      Padding(
                                        padding: const EdgeInsets.only(bottom: 6),
                                        child: Row(
                                          children: [
                                            SizedBox(
                                              width: 28,
                                              child: Text('${order.items[i].quantity}x', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: LuxTheme.goldBase)),
                                            ),
                                            Expanded(
                                              child: Text(order.items[i].product.name, style: const TextStyle(fontSize: 13, color: LuxTheme.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis),
                                            ),
                                            Text(formatCurrency(order.items[i].subtotal), style: const TextStyle(fontSize: 13, color: LuxTheme.textMuted)),
                                          ],
                                        ),
                                      ),
                                    if (order.items.length > 3)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 4),
                                        child: Text(
                                          '+ ${order.items.length - 3} item lainnya...',
                                          style: const TextStyle(fontSize: 12, fontStyle: FontStyle.italic, color: LuxTheme.textMuted),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 16),
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: () {
                                        ref.read(savedOrdersProvider.notifier).deleteOrder(order.id);
                                      },
                                      icon: const Icon(Icons.delete_outline, size: 16),
                                      label: const Text('Hapus'),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: LuxTheme.error,
                                        side: const BorderSide(color: LuxTheme.error),
                                        padding: const EdgeInsets.symmetric(vertical: 12),
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    flex: 2,
                                    child: ElevatedButton.icon(
                                      onPressed: () {
                                        final items = ref.read(savedOrdersProvider.notifier).loadOrder(order.id);
                                        // Clear current cart and load saved items
                                        ref.read(cartProvider.notifier).clear();
                                        for (final item in items) {
                                          for (int i = 0; i < item.quantity; i++) {
                                            ref.read(cartProvider.notifier).addItem(item.product);
                                          }
                                        }
                                        ref.read(activeSavedOrderIdProvider.notifier).state = order.id;
                                        ref.read(activeSavedOrderNameProvider.notifier).state = order.tableName;
                                        Navigator.pop(ctx);
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(
                                            content: Text('Pesanan "${order.tableName}" dimuat ke kasir', style: const TextStyle(color: LuxTheme.bgDark)),
                                            backgroundColor: LuxTheme.goldBase,
                                          ),
                                        );
                                      },
                                      icon: const Icon(Icons.shopping_cart_checkout, size: 16),
                                      label: const Text('Muat Transaksi', style: TextStyle(fontWeight: FontWeight.w600)),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: LuxTheme.goldBase,
                                        foregroundColor: LuxTheme.bgDark,
                                        padding: const EdgeInsets.symmetric(vertical: 12),
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
