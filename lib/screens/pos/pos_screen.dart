import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../config/permissions.dart';
import '../../features/cash_shift/providers/cash_register_status_provider.dart';
import '../../features/cash_shift/widgets/cash_register_actions.dart';
import '../../features/lock/providers/lock_provider.dart';
import '../../models/cart_item.dart';
import '../../models/product.dart';
import '../../providers/cart_provider.dart';
import '../../providers/connectivity_provider.dart';
import '../../providers/product_provider.dart';
import '../../providers/rbac_provider.dart';
import '../../providers/saved_order_provider.dart';
import '../../providers/settings_provider.dart';
import '../../utils/app_error_message.dart';
import '../../utils/currency_formatter.dart';
import '../../utils/responsive.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/hamburger_button.dart';
import 'widgets/cart_panel.dart';
import 'widgets/open_cash_register_popup.dart';
import 'widgets/product_card.dart';
import 'widgets/saved_orders_sheet.dart';

class PosScreen extends ConsumerStatefulWidget {
  const PosScreen({super.key});

  @override
  ConsumerState<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends ConsumerState<PosScreen> {
  late final TextEditingController _searchController;
  String? _promptedRegisterId;
  String? _promptedOccupiedId;

  /// Tambah ke keranjang dengan pembatasan sisa stok (hanya bila toko
  /// mengaktifkan inventaris DAN produk melacak stok).
  void _addToCart(Product product) {
    if (ref.read(cashRegisterStatusProvider).mode ==
        CashRegisterMode.openByOther) {
      return;
    }
    if (ref.read(blockedCartProductIdsProvider).contains(product.id)) return;
    final inventoryEnabled = ref.read(settingsProvider).inventoryEnabled;
    final added = ref
        .read(cartProvider.notifier)
        .addItem(
          product,
          checkStock: inventoryEnabled && product.trackStock,
          availableStock: product.currentStock,
        );

    if (!added) {
      final remaining = product.currentStock < 0 ? 0 : product.currentStock;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            remaining == 0
                ? 'Stok ${product.name} habis.'
                : 'Stok ${product.name} hanya tersisa $remaining. '
                      'Kurangi jumlah di keranjang untuk menambah lagi.',
          ),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  @override
  void initState() {
    super.initState();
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
    final status = ref.watch(cashRegisterStatusProvider);
    final canOpen = ref.watch(canProvider(Perm.shiftOpen));
    final offline = ref.watch(isOfflineProvider);
    final occupied = status.mode == CashRegisterMode.openByOther;
    final occupiedId = occupied ? status.shift?.id : null;
    final registerId = status.register?.id;
    final isCurrent = ModalRoute.isCurrentOf(context) == true;
    if (isCurrent &&
        canOpen &&
        !offline &&
        status.mode == CashRegisterMode.closed &&
        registerId != null &&
        registerId != _promptedRegisterId) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted ||
            ModalRoute.of(context)?.isCurrent != true ||
            _promptedRegisterId == registerId) {
          return;
        }
        final latest = ref.read(cashRegisterStatusProvider);
        if (latest.mode != CashRegisterMode.closed ||
            latest.register?.id != registerId) {
          return;
        }
        _promptedRegisterId = registerId;
        showOpenCashier(context, ref);
      });
    }
    if (status.mode == CashRegisterMode.open || occupied) {
      _promptedRegisterId = null;
    }
    if (status.mode == CashRegisterMode.closed) _promptedOccupiedId = null;
    if (isCurrent && occupiedId != null && occupiedId != _promptedOccupiedId) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted ||
            ModalRoute.of(context)?.isCurrent != true ||
            _promptedOccupiedId == occupiedId) {
          return;
        }
        final latest = ref.read(cashRegisterStatusProvider);
        if (latest.mode != CashRegisterMode.openByOther ||
            latest.shift?.id != occupiedId) {
          return;
        }
        _promptedOccupiedId = occupiedId;
        final close = await showDialog<bool>(
          context: context,
          builder: (_) => const OccupiedCashRegisterDialog(),
        );
        if (!context.mounted || close != true) return;
        final current = ref.read(cashRegisterStatusProvider);
        if (current.mode == CashRegisterMode.openByOther &&
            current.shift?.id == occupiedId &&
            ref.read(canProvider(Perm.shiftClose)) &&
            !ref.read(isOfflineProvider)) {
          await showCloseCashier(context, current.shift!);
        }
      });
    }
    if (occupied) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Kasir'),
          leading: const AppHamburgerButton(),
        ),
        drawer: context.isTablet ? null : const AppDrawer(),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: CashRegisterNotice(status: status),
          ),
        ),
      );
    }
    final cart = ref.watch(cartProvider);
    final cartItemCount = ref.watch(cartItemCountProvider);
    final cartTotal = ref.watch(cartTotalProvider);
    final isTablet = context.isTablet;

    return LayoutBuilder(
      builder: (context, constraints) {
        final hasPermanentCart = isTablet && constraints.maxWidth >= 720;
        final cartWidth = (constraints.maxWidth * 0.38).clamp(320.0, 380.0);

        final pos = Scaffold(
          backgroundColor: const Color(0xFFF7F9FB),
          drawer: isTablet ? null : const AppDrawer(),
          body: SafeArea(
            child: Column(
              children: [
                if (status.mode == CashRegisterMode.noActive ||
                    status.shift?.isStale == true)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: CashRegisterNotice(status: status),
                    ),
                  ),
                Expanded(
                  child: hasPermanentCart
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: _buildCatalogPanel(
                                context,
                                cart,
                                hasPermanentCart: true,
                              ),
                            ),
                            CartPanel(width: cartWidth),
                          ],
                        )
                      : _buildCatalogPanel(
                          context,
                          cart,
                          hasPermanentCart: false,
                        ),
                ),
              ],
            ),
          ),
          floatingActionButtonLocation:
              FloatingActionButtonLocation.centerFloat,
          floatingActionButton: hasPermanentCart || cart.isEmpty
              ? null
              : _buildMobileCartBar(context, cartItemCount, cartTotal),
        );

        return pos;
      },
    );
  }

  /// Katalog produk: pencarian, filter kategori, dan grid kartu produk.
  /// Dipakai utuh di ponsel dan sebagai zona kiri di tablet.
  Widget _buildCatalogPanel(
    BuildContext context,
    List<CartItem> cart, {
    bool hasPermanentCart = false,
  }) {
    final filteredProducts = ref.watch(filteredProductsProvider);
    final options = categoryOptions(
      ref.watch(activeProductsProvider).value ?? const [],
      ref.watch(productCategoriesProvider).value ?? const [],
    );
    final selection = ref.watch(posCategoryProvider);
    final selectedCategory = options.any((option) => option.key == selection)
        ? selection
        : null;
    final savedOrders = ref.watch(savedOrdersProvider);

    return Column(
      children: [
        // ─── Header: Menu + Search + Saved Orders ───
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
          child: Row(
            children: [
              const AppHamburgerButton(size: 42),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 42,
                  child: TextField(
                    controller: _searchController,
                    onChanged: (value) {
                      ref.read(posSearchQueryProvider.notifier).update(value);
                      setState(() {});
                    },
                    style: GoogleFonts.inter(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                      color: const Color(0xFF0F172A),
                    ),
                    textAlignVertical: TextAlignVertical.center,
                    decoration: InputDecoration(
                      hintText: 'Cari menu...',
                      hintStyle: GoogleFonts.inter(
                        fontSize: 13.5,
                        color: const Color(0xFF94A3B8),
                        fontWeight: FontWeight.w400,
                      ),
                      prefixIcon: const Icon(
                        Icons.search_rounded,
                        size: 19,
                        color: Color(0xFF64748B),
                      ),
                      suffixIcon: _searchController.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: Color(0xFF64748B),
                              ),
                              onPressed: () {
                                _searchController.clear();
                                ref
                                    .read(posSearchQueryProvider.notifier)
                                    .update('');
                                setState(() {});
                              },
                              splashRadius: 16,
                            )
                          : null,
                      filled: true,
                      fillColor: Colors.white,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(
                          color: Color(0xFFE2E8F0),
                          width: 1,
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(
                          color: Color(0xFFE2E8F0),
                          width: 1,
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(
                          color: Color(0xFF0F172A),
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              // Pesanan tersimpan
              InkWell(
                onTap: () {
                  if (savedOrders.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Belum ada pesanan tersimpan'),
                        behavior: SnackBarBehavior.floating,
                        duration: Duration(seconds: 2),
                      ),
                    );
                    return;
                  }
                  SavedOrdersSheet.show(context);
                },
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: const Color(0xFFE2E8F0),
                      width: 1,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Badge(
                    isLabelVisible: savedOrders.isNotEmpty,
                    label: Text(
                      '${savedOrders.length}',
                      style: GoogleFonts.inter(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    backgroundColor: const Color(0xFF0F172A),
                    child: Icon(
                      savedOrders.isNotEmpty
                          ? Icons.bookmark_rounded
                          : Icons.bookmark_outline_rounded,
                      color: savedOrders.isNotEmpty
                          ? const Color(0xFF0F172A)
                          : const Color(0xFF64748B),
                      size: 20,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              IconButton(
                tooltip: 'Kunci layar',
                onPressed: ref.watch(isOfflineProvider)
                    ? null
                    : () => ref.read(lockProvider.notifier).lock(),
                icon: const Icon(Icons.lock_outline_rounded, size: 20),
              ),
            ],
          ),
        ),

        // ─── Category Filter Chips ───
        SizedBox(
          height: 38,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              _categoryChip(
                'Semua',
                Icons.grid_view_rounded,
                selectedCategory == null,
                () => ref.read(posCategoryProvider.notifier).select(null),
              ),
              for (final option in options) ...[
                const SizedBox(width: 8),
                _categoryChip(
                  option.value,
                  _categoryIcon(option.value),
                  selectedCategory == option.key,
                  () =>
                      ref.read(posCategoryProvider.notifier).select(option.key),
                ),
              ],
            ],
          ),
        ),

        const SizedBox(height: 10),

        // ─── Products Grid ───
        Expanded(
          child: filteredProducts.when(
            data: (products) {
              if (products.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 32,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            alignment: Alignment.center,
                            child: const Icon(
                              Icons.search_off_rounded,
                              size: 22,
                              color: Color(0xFF64748B),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Menu Tidak Ditemukan',
                            style: GoogleFonts.inter(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF0F172A),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Tidak ada produk yang cocok dengan pencarian atau filter kategori saat ini.',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              color: const Color(0xFF64748B),
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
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
                      16,
                      4,
                      16,
                      // Bar melayang hanya ada di ponsel.
                      !hasPermanentCart && cart.isNotEmpty ? 100 : 20,
                    ),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: crossAxisCount,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                      mainAxisExtent: 118,
                    ),
                    itemCount: products.length,
                    itemBuilder: (context, index) {
                      final product = products[index];
                      final cartState = ref.watch(cartProvider);
                      final cartItem = cartState.where(
                        (item) => item.product.id == product.id,
                      );
                      final qty = cartItem.isNotEmpty
                          ? cartItem.first.quantity
                          : 0;

                      return ProductCard(
                        product: product,
                        inventoryEnabled: ref
                            .watch(settingsProvider)
                            .inventoryEnabled,
                        quantity: qty,
                        onAdd: () => _addToCart(product),
                        onRemove: () =>
                            ref.read(cartProvider.notifier).removeItem(product),
                      );
                    },
                  );
                },
              );
            },
            loading: () => const Center(
              child: CircularProgressIndicator(
                color: Color(0xFF0F172A),
                strokeWidth: 2,
              ),
            ),
            error: (e, _) => Center(
              child: Text(
                userMessage(e),
                style: GoogleFonts.inter(
                  color: const Color(0xFFDC2626),
                  fontSize: 13,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Bar keranjang melayang, khusus ponsel. Di tablet tiket sudah tampil
  /// permanen di panel kanan, jadi bar ini tidak dipasang.
  Widget _buildMobileCartBar(
    BuildContext context,
    int cartItemCount,
    int cartTotal,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _showCart(context),
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF0F172A),
              borderRadius: BorderRadius.circular(14),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x18000000),
                  blurRadius: 16,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.shopping_bag_outlined,
                    color: Colors.white,
                    size: 19,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$cartItemCount item terpilih',
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: const Color(0xFF94A3B8),
                        ),
                      ),
                      Text(
                        formatCurrency(cartTotal),
                        style: GoogleFonts.inter(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          letterSpacing: -0.2,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Text(
                    'Lihat Pesanan',
                    style: GoogleFonts.inter(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF0F172A),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Ikon chip mengikuti makna nama kategori, bukan daftar tetap, supaya
  /// kategori buatan pemilik tetap punya penanda visual.
  IconData _categoryIcon(String name) {
    final lower = name.toLowerCase();
    if (lower.contains('minum') || lower.contains('kopi')) {
      return Icons.local_cafe_rounded;
    }
    if (lower.contains('makan') || lower.contains('nasi')) {
      return Icons.restaurant_rounded;
    }
    if (lower.contains('snack') || lower.contains('cemilan')) {
      return Icons.cookie_outlined;
    }
    return Icons.label_outline_rounded;
  }

  Widget _categoryChip(
    String label,
    IconData icon,
    bool isSelected,
    VoidCallback onTap,
  ) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7.5),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF0F172A) : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected
                ? const Color(0xFF0F172A)
                : const Color(0xFFE2E8F0),
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: isSelected
                  ? const Color(0x100F172A)
                  : const Color(0x04000000),
              blurRadius: 4,
              offset: const Offset(0, 1.5),
            ),
          ],
        ),
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: isSelected ? Colors.white : const Color(0xFF64748B),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 12.5,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                color: isSelected ? Colors.white : const Color(0xFF334155),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showCart(BuildContext context) {
    context.push('/cart');
  }
}
