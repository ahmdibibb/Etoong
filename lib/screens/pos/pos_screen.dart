import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../config/app_theme.dart';
import '../../config/permissions.dart';
import '../../features/cash_shift/providers/cash_register_status_provider.dart';
import '../../features/cash_shift/widgets/cash_register_actions.dart';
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
          leading: context.isTablet
              ? null
              : const AppHamburgerButton(size: 48),
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: CashRegisterNotice(status: status),
          ),
        ),
      );
    }

    final isTablet = context.isTablet;
    final keyboardOpen =
        MediaQuery.viewInsetsOf(context).bottom > 0 ||
        View.of(context).viewInsets.bottom > 0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final hasPermanentCart = isTablet && constraints.maxWidth >= 720;
        final cartWidth = (constraints.maxWidth * 0.38).clamp(320.0, 380.0);

        return Scaffold(
          backgroundColor: AppColors.bg,
          body: SafeArea(
            bottom: hasPermanentCart,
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
                                hasPermanentCart: true,
                              ),
                            ),
                            CartPanel(width: cartWidth),
                          ],
                        )
                      : Stack(
                          children: [
                            Positioned.fill(
                              child: _buildCatalogPanel(
                                context,
                                hasPermanentCart: false,
                              ),
                            ),
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 0,
                              child: _MobileStickyCheckoutBar(
                                hideForKeyboard: keyboardOpen,
                                onOpenCart: () => _showCart(context),
                              ),
                            ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Katalog produk: pencarian, filter kategori, dan grid kartu produk.
  /// Dipakai utuh di ponsel dan sebagai zona kiri di tablet.
  Widget _buildCatalogPanel(
    BuildContext context, {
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
    final compact = !context.isTablet && context.isLandscape;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      children: [
        // ─── Header: Menu + Search + Saved Orders ───
        Padding(
          padding: EdgeInsets.fromLTRB(16, compact ? 6 : 14, 16, 8),
          child: Row(
            children: [
              if (!context.isTablet) ...[
                const AppHamburgerButton(size: 48),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: TextField(
                    controller: _searchController,
                    onChanged: (value) {
                      ref.read(posSearchQueryProvider.notifier).update(value);
                      setState(() {});
                    },
                    style: (textTheme.bodyMedium ?? const TextStyle(fontSize: 14))
                        .copyWith(
                          fontWeight: FontWeight.w500,
                          color: AppColors.textPrimary,
                        ),
                    textAlignVertical: TextAlignVertical.center,
                    decoration: InputDecoration(
                      hintText: 'Cari menu...',
                      hintStyle:
                          (textTheme.bodyMedium ?? const TextStyle(fontSize: 14))
                              .copyWith(color: AppColors.textSecondary),
                      prefixIcon: const Icon(
                        Icons.search_rounded,
                        size: 19,
                        color: AppColors.textSecondary,
                      ),
                      suffixIcon: _searchController.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: AppColors.textSecondary,
                              ),
                              onPressed: () {
                                _searchController.clear();
                                ref
                                    .read(posSearchQueryProvider.notifier)
                                    .update('');
                                setState(() {});
                              },
                              constraints: const BoxConstraints(
                                minWidth: 48,
                                minHeight: 48,
                              ),
                            )
                          : null,
                      filled: true,
                      fillColor: AppColors.surface,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                        borderSide: const BorderSide(
                          color: AppColors.border,
                          width: 1,
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                        borderSide: const BorderSide(
                          color: AppColors.border,
                          width: 1,
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                        borderSide: const BorderSide(
                          color: AppColors.primary,
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              IconButton(
                tooltip: 'Pesanan tersimpan',
                style: IconButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  backgroundColor: AppColors.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                    side: const BorderSide(color: AppColors.border),
                  ),
                ),
                onPressed: () {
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
                icon: Badge(
                  isLabelVisible: savedOrders.isNotEmpty,
                  label: Text(
                    '${savedOrders.length}',
                    style: (textTheme.labelSmall ?? const TextStyle(fontSize: 10))
                        .copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.onPrimary,
                        )
                        .tnum,
                  ),
                  backgroundColor: AppColors.primary,
                  child: Icon(
                    savedOrders.isNotEmpty
                        ? Icons.bookmark_rounded
                        : Icons.bookmark_outline_rounded,
                    color: savedOrders.isNotEmpty
                        ? AppColors.primary
                        : AppColors.textSecondary,
                    size: 20,
                  ),
                ),
              ),
            ],
          ),
        ),

        // ─── Category Filter Chips ───
        SizedBox(
          height: 48,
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

        SizedBox(height: compact ? 4 : 10),

        // ─── Products Grid ───
        Expanded(
          child: filteredProducts.when(
            data: (products) {
              if (products.isEmpty) {
                return Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 32,
                      ),
                      decoration: AppColors.cardDecoration(
                        radius: AppTheme.radiusLg,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: AppColors.surfaceMuted,
                              borderRadius: BorderRadius.circular(
                                AppTheme.radiusMd,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: const Icon(
                              Icons.search_off_rounded,
                              size: 22,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Menu Tidak Ditemukan',
                            style: (textTheme.titleMedium ??
                                    const TextStyle(fontSize: 15))
                                .copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Tidak ada produk yang cocok dengan pencarian atau filter kategori saat ini.',
                            textAlign: TextAlign.center,
                            style: (textTheme.bodySmall ??
                                    const TextStyle(fontSize: 12))
                                .copyWith(
                                  color: AppColors.textSecondary,
                                  height: 1.4,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }

              return Consumer(
                builder: (context, ref, _) {
                  // Hanya dengarkan apakah keranjang kosong/terisi agar GridView
                  // tidak rebuild seluruh kartu ketika qty satu item berubah.
                  final hasCartItems =
                      !hasPermanentCart &&
                      ref.watch(cartProvider.select((c) => c.isNotEmpty));

                  return LayoutBuilder(
                    builder: (context, constraints) {
                      final textScale = MediaQuery.textScalerOf(context).scale(1);
                      final extraScale = (textScale - 1.0).clamp(0.0, 2.0);
                      int crossAxisCount = 2;
                      if (constraints.maxWidth > 900) {
                        crossAxisCount = 4;
                      } else if (constraints.maxWidth > 600) {
                        crossAxisCount = 3;
                      }

                      final bottomReserve = hasCartItems
                          ? (116.0 + (extraScale * 40.0))
                          : 20.0;

                      return GridView.builder(
                        padding: EdgeInsets.fromLTRB(16, 4, 16, bottomReserve),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: crossAxisCount,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                          mainAxisExtent: 196.0 + (extraScale * 110.0),
                        ),
                        itemCount: products.length,
                        itemBuilder: (context, index) {
                          final product = products[index];
                          return ProductCard(
                            key: ValueKey(product.id),
                            product: product,
                            onAdd: () => _addToCart(product),
                            onRemove: () => ref
                                .read(cartProvider.notifier)
                                .removeItem(product),
                          );
                        },
                      );
                    },
                  );
                },
              );
            },
            loading: () => const Center(
              child: CircularProgressIndicator(
                color: AppColors.primary,
                strokeWidth: 2,
              ),
            ),
            error: (e, _) => Center(
              child: Text(
                userMessage(e),
                style: (textTheme.bodyMedium ?? const TextStyle(fontSize: 13))
                    .copyWith(color: AppColors.error),
              ),
            ),
          ),
        ),
      ],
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
    final textTheme = Theme.of(context).textTheme;
    return FilterChip(
      selected: isSelected,
      onSelected: (_) => onTap(),
      showCheckmark: false,
      avatar: Icon(
        icon,
        size: 15,
        color: isSelected ? AppColors.onPrimary : AppColors.textSecondary,
      ),
      label: Text(
        label,
        style: (textTheme.labelMedium ?? const TextStyle(fontSize: 12)).copyWith(
          fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
          color: isSelected ? AppColors.onPrimary : AppColors.textSecondary,
        ),
      ),
      backgroundColor: AppColors.surfaceMuted,
      selectedColor: AppColors.primary,
      side: BorderSide(
        color: isSelected ? AppColors.primary : AppColors.border,
      ),
      shape: const StadiumBorder(),
      materialTapTargetSize: MaterialTapTargetSize.padded,
    );
  }

  void _showCart(BuildContext context) {
    context.push('/cart');
  }
}

/// Sticky checkout bar di bagian bawah POS khusus ponsel saat keranjang
/// tidak kosong dan keyboard tidak terbuka (`"N item · Rp X"` + `"Lanjut"`).
class _MobileStickyCheckoutBar extends ConsumerWidget {
  const _MobileStickyCheckoutBar({
    required this.hideForKeyboard,
    required this.onOpenCart,
  });

  final bool hideForKeyboard;
  final VoidCallback onOpenCart;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (hideForKeyboard) return const SizedBox.shrink();

    final itemCount = ref.watch(cartItemCountProvider);
    if (itemCount <= 0) return const SizedBox.shrink();

    final cartTotal = ref.watch(cartTotalProvider);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: const Border(top: BorderSide(color: AppColors.border)),
        boxShadow: AppTheme.shadowMd,
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '$itemCount item · ${formatCurrency(cartTotal)}',
                  style: AppTextStyles.priceMd.copyWith(
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              FilledButton(
                onPressed: onOpenCart,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(92, 48),
                  backgroundColor: AppColors.primary,
                  foregroundColor: AppColors.onPrimary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                  ),
                ),
                child: const Text('Lanjut'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
