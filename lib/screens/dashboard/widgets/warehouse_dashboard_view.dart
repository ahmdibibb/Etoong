import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../config/app_theme.dart';
import '../../../config/permissions.dart';
import '../../../features/purchasing/models/purchase_invoice.dart';
import '../../../features/purchasing/providers/purchasing_providers.dart';
import '../../../models/product.dart';
import '../../../models/stock_movement.dart';
import '../../../models/stock_opname_session.dart';
import '../../../providers/connectivity_provider.dart';
import '../../../providers/inventory_provider.dart';
import '../../../providers/product_provider.dart';
import '../../../providers/rbac_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../../providers/stock_opname_provider.dart';
import '../../../utils/app_error_message.dart';
import '../../../utils/date_format.dart';
import '../../../utils/responsive.dart';
import '../../../widgets/hamburger_button.dart';

/// Beranda khusus peran Gudang (K49) dan fallback Staf lama:
/// - Stok menipis
/// - Pembelian menunggu diterima
/// - Opname berjalan / menunggu review
/// - Mutasi stok terakhir
/// Tanpa kartu penjualan atau ringkasan omzet.
class WarehouseDashboardView extends ConsumerWidget {
  const WarehouseDashboardView({super.key, required this.onRefresh});

  final Future<void> Function() onRefresh;

  static const Set<String> _pendingOpnameStatuses = {
    'draft',
    'counting',
    'in_progress',
    'review',
    'recount',
    'awaiting_approval',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final storeName = ref.watch(settingsProvider.select((s) => s.storeName));
    final offline = ref.watch(isOfflineProvider);
    final productsAsync = ref.watch(productsProvider);
    final canPurchasing =
        canWidget(ref, Perm.purchasingReceive) ||
        canWidget(ref, Perm.purchasingManage);
    final canOpname = canWidget(ref, Perm.opnameCount);
    final canReviewOpname = canWidget(ref, Perm.opnameReview);
    final canInventory = canWidget(ref, Perm.inventoryView);
    final purchasesAsync = canPurchasing
        ? ref.watch(purchaseInvoicesProvider)
        : null;
    final opnameAsync = canOpname
        ? ref.watch(stockOpnameSessionsProvider)
        : null;
    final movementsAsync = canInventory
        ? ref.watch(stockMovementsProvider)
        : null;
    final isTablet = context.isTablet;

    final lowStockProducts =
        (productsAsync.asData?.value ?? const <Product>[])
            .where((product) => product.isLowStock)
            .toList()
          ..sort((a, b) => a.currentStock.compareTo(b.currentStock));

    final pendingPurchases =
        (purchasesAsync?.asData?.value ?? const <PurchaseInvoice>[])
            .where((inv) => inv.status == 'draft' || inv.status == 'partial')
            .toList();

    final pendingOpnames =
        (opnameAsync?.asData?.value ?? const <StockOpnameSession>[])
            .where((s) => _pendingOpnameStatuses.contains(s.status))
            .toList();

    final cards = <Widget>[
      _LowStockSection(
        productsAsync: productsAsync,
        lowStock: lowStockProducts,
      ),
      if (canPurchasing)
        _PendingPurchasingSection(
          purchasesAsync: purchasesAsync!,
          pending: pendingPurchases,
        ),
      if (canOpname)
        _PendingOpnameSection(
          opnameAsync: opnameAsync!,
          sessions: pendingOpnames,
          canReview: canReviewOpname,
        ),
      if (canInventory)
        _RecentMovementsSection(movementsAsync: movementsAsync!),
    ];

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: onRefresh,
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: isTablet ? 1120 : double.infinity,
              ),
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(
                  isTablet ? 28 : 16,
                  16,
                  isTablet ? 28 : 16,
                  32,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _WarehouseHeader(
                      storeName: storeName,
                      onRefresh: offline ? null : () => onRefresh(),
                    ),
                    const SizedBox(height: 16),
                    _WarehouseCounters(
                      lowStockCount: lowStockProducts.length,
                      pendingPurchaseCount: canPurchasing
                          ? pendingPurchases.length
                          : null,
                      pendingOpnameCount: canOpname
                          ? pendingOpnames.length
                          : null,
                    ),
                    const SizedBox(height: 16),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final cols = constraints.maxWidth >= 820 ? 2 : 1;
                        if (cols == 1) {
                          return Column(
                            children: [
                              for (var i = 0; i < cards.length; i++) ...[
                                if (i > 0) const SizedBox(height: 16),
                                cards[i],
                              ],
                            ],
                          );
                        }
                        const spacing = 16.0;
                        final width = (constraints.maxWidth - spacing) / 2;
                        return Wrap(
                          spacing: spacing,
                          runSpacing: spacing,
                          children: [
                            for (final card in cards)
                              SizedBox(width: width, child: card),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WarehouseHeader extends StatelessWidget {
  const _WarehouseHeader({required this.storeName, required this.onRefresh});

  final String storeName;
  final VoidCallback? onRefresh;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (!context.isTablet) ...[
          const AppHamburgerButton(size: 48),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Beranda Gudang',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  fontSize: context.isTablet ? 22 : 20,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              if (storeName.trim().isNotEmpty)
                Text(
                  storeName.trim(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Muat ulang',
          style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: onRefresh,
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
    );
  }
}

class _WarehouseCounters extends StatelessWidget {
  const _WarehouseCounters({
    required this.lowStockCount,
    required this.pendingPurchaseCount,
    required this.pendingOpnameCount,
  });

  final int lowStockCount;
  final int? pendingPurchaseCount;
  final int? pendingOpnameCount;

  @override
  Widget build(BuildContext context) {
    final pills = [
      _CountTile(
        label: 'Stok menipis',
        value: '$lowStockCount produk',
        highlight: lowStockCount > 0,
      ),
      if (pendingPurchaseCount != null)
        _CountTile(
          label: 'Pembelian menunggu',
          value: '$pendingPurchaseCount faktur',
          highlight: pendingPurchaseCount! > 0,
        ),
      if (pendingOpnameCount != null)
        _CountTile(
          label: 'Opname berjalan',
          value: '$pendingOpnameCount sesi',
          highlight: pendingOpnameCount! > 0,
        ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 680 ? pills.length : 1;
        const spacing = 12.0;
        final width = (constraints.maxWidth - spacing * (cols - 1)) / cols;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final pill in pills) SizedBox(width: width, child: pill),
          ],
        );
      },
    );
  }
}

class _CountTile extends StatelessWidget {
  const _CountTile({
    required this.label,
    required this.value,
    required this.highlight,
  });

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: highlight ? AppColors.warningSurface : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: highlight ? AppColors.warning : AppColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: highlight ? AppColors.onWarningSurface : AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: GoogleFonts.inter(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: highlight ? AppColors.onWarningSurface : AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _LowStockSection extends StatelessWidget {
  const _LowStockSection({required this.productsAsync, required this.lowStock});

  final AsyncValue<List<Product>> productsAsync;
  final List<Product> lowStock;

  @override
  Widget build(BuildContext context) {
    return _SectionShell(
      title: 'Stok menipis (${lowStock.length})',
      actionLabel: 'Lihat Produk',
      onAction: () => GoRouter.maybeOf(context)?.go('/products'),
      child: productsAsync.when(
        loading: () => const _BusyBox(),
        error: (err, _) => _ErrorBox(userMessage(err)),
        data: (_) {
          if (lowStock.isEmpty) {
            return const _EmptyNote(
              'Semua stok produk aman di atas batas minimum.',
            );
          }
          return Column(
            children: [
              for (final product in lowStock.take(6))
                _ItemRow(
                  title: product.name,
                  subtitle: product.category,
                  trailingText: product.currentStock <= 0
                      ? 'Habis (min ${product.minStock})'
                      : 'Stok ${product.currentStock} / min ${product.minStock}',
                  trailingHighlight: true,
                ),
            ],
          );
        },
      ),
    );
  }
}

class _PendingPurchasingSection extends StatelessWidget {
  const _PendingPurchasingSection({
    required this.purchasesAsync,
    required this.pending,
  });

  final AsyncValue<List<PurchaseInvoice>> purchasesAsync;
  final List<PurchaseInvoice> pending;

  @override
  Widget build(BuildContext context) {
    return _SectionShell(
      title: 'Pembelian menunggu diterima',
      actionLabel: 'Lihat Semua',
      onAction: () => GoRouter.maybeOf(context)?.go('/purchasing'),
      child: purchasesAsync.when(
        loading: () => const _BusyBox(),
        error: (err, _) => _ErrorBox(userMessage(err)),
        data: (_) {
          if (pending.isEmpty) {
            return const _EmptyNote(
              'Tidak ada pembelian yang menunggu diterima.',
            );
          }
          return Column(
            children: [
              for (final inv in pending.take(5))
                _ItemRow(
                  title: inv.invoiceNumber,
                  subtitle: inv.supplier?.name ?? 'Pemasok',
                  trailingText: inv.status == 'partial'
                      ? 'Sebagian diterima'
                      : 'Draft',
                  trailingHighlight: inv.status == 'partial',
                  onTap: () =>
                      GoRouter.maybeOf(context)?.push('/purchasing/${inv.id}'),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _PendingOpnameSection extends StatelessWidget {
  const _PendingOpnameSection({
    required this.opnameAsync,
    required this.sessions,
    required this.canReview,
  });

  final AsyncValue<List<StockOpnameSession>> opnameAsync;
  final List<StockOpnameSession> sessions;
  final bool canReview;

  static String _statusLabel(String status) {
    switch (status) {
      case 'draft':
        return 'Draft';
      case 'counting':
      case 'in_progress':
        return 'Menghitung';
      case 'recount':
        return 'Hitung ulang';
      case 'review':
        return 'Menunggu review';
      case 'awaiting_approval':
        return 'Menunggu persetujuan';
      default:
        return status;
    }
  }

  @override
  Widget build(BuildContext context) {
    return _SectionShell(
      title: 'Opname berjalan / menunggu review',
      actionLabel: 'Lihat Semua',
      onAction: () => GoRouter.maybeOf(context)?.go('/stock-opname'),
      child: opnameAsync.when(
        loading: () => const _BusyBox(),
        error: (err, _) => _ErrorBox(userMessage(err)),
        data: (_) {
          if (sessions.isEmpty) {
            return const _EmptyNote(
              'Tidak ada sesi opname yang perlu ditindaklanjuti.',
            );
          }
          return Column(
            children: [
              for (final s in sessions.take(5))
                _ItemRow(
                  title: s.referenceNumber?.trim().isNotEmpty == true
                      ? s.referenceNumber!
                      : AppDateFormat.dateShortId.format(s.sessionDate),
                  subtitle: AppDateFormat.dateShortId.format(s.sessionDate),
                  trailingText: _statusLabel(s.status),
                  trailingHighlight:
                      s.status == 'review' || s.status == 'awaiting_approval',
                  onTap: () {
                    final needsReview =
                        s.status == 'review' || s.status == 'awaiting_approval';
                    final target = (needsReview && canReview)
                        ? '/stock-opname/${s.id}/review'
                        : '/stock-opname/${s.id}';
                    GoRouter.maybeOf(context)?.push(target);
                  },
                ),
            ],
          );
        },
      ),
    );
  }
}

class _RecentMovementsSection extends StatelessWidget {
  const _RecentMovementsSection({required this.movementsAsync});

  final AsyncValue<List<StockMovement>> movementsAsync;

  @override
  Widget build(BuildContext context) {
    return _SectionShell(
      title: 'Mutasi stok terakhir',
      actionLabel: 'Lihat Semua',
      onAction: () => GoRouter.maybeOf(context)?.go('/inventory'),
      child: movementsAsync.when(
        loading: () => const _BusyBox(),
        error: (err, _) => _ErrorBox(userMessage(err)),
        data: (items) {
          if (items.isEmpty) {
            return const _EmptyNote('Belum ada mutasi stok tercatat.');
          }
          return Column(
            children: [
              for (final m in items.take(6))
                _ItemRow(
                  title: m.productName ?? 'Produk',
                  subtitle:
                      '${m.typeLabel} · ${AppDateFormat.timeHm.format(m.occurredAt.toLocal())}',
                  trailingText:
                      '${m.quantityDelta > 0 ? '+' : ''}${m.quantityDelta}',
                  trailingHighlight: m.quantityDelta < 0,
                ),
            ],
          );
        },
      ),
    );
  }
}

class _SectionShell extends StatelessWidget {
  const _SectionShell({
    required this.title,
    required this.actionLabel,
    required this.onAction,
    required this.child,
  });

  final String title;
  final String actionLabel;
  final VoidCallback onAction;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              Text(
                title,
                style: GoogleFonts.inter(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: onAction,
                child: Text(actionLabel),
              ),
            ],
          ),
          const SizedBox(height: 6),
          child,
        ],
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({
    required this.title,
    required this.subtitle,
    required this.trailingText,
    this.trailingHighlight = false,
    this.onTap,
  });

  final String title;
  final String subtitle;
  final String trailingText;
  final bool trailingHighlight;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final badge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: trailingHighlight
            ? AppColors.warningSurface
            : AppColors.surfaceLight,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        trailingText,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: trailingHighlight
              ? AppColors.onWarningSurface
              : AppColors.textPrimary,
        ),
      ),
    );
    final stackBadge = MediaQuery.textScalerOf(context).scale(12) >= 12 * 1.3;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          child: stackBadge
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    if (subtitle.isNotEmpty)
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    const SizedBox(height: 6),
                    badge,
                  ],
                )
              : Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          if (subtitle.isNotEmpty)
                            Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    badge,
                  ],
                ),
        ),
      ),
    );
  }
}

class _BusyBox extends StatelessWidget {
  const _BusyBox();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 20),
      child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
    );
  }
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text(
        message,
        style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
      ),
    );
  }
}

class _EmptyNote extends StatelessWidget {
  const _EmptyNote(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Text(
        message,
        style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
      ),
    );
  }
}
