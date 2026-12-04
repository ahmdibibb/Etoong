import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../config/app_theme.dart';
import '../../../providers/product_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../../utils/responsive.dart';
import '../../../widgets/hamburger_button.dart';
import 'dashboard_cash_register_status.dart';

/// Top App Bar untuk Tablet Dashboard.
/// Menampilkan indikator shift kasir, status printer, dan lonceng stok rendah.
class TabletDashboardHeader extends ConsumerWidget {
  const TabletDashboardHeader({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final printerName = ref.watch(
      settingsProvider.select((s) => s.printerName),
    );
    final productsAsync = ref.watch(productsProvider);

    final hasPrinter = printerName != null && printerName.trim().isNotEmpty;
    final printerLabel = hasPrinter
        ? '$printerName Tersimpan'
        : 'Belum Ada Printer';

    final lowStockCount =
        productsAsync.value?.where((product) => product.isLowStock).length ?? 0;
    final labelStyle = Theme.of(context).textTheme.labelSmall;

    return Container(
      constraints: const BoxConstraints(minHeight: 64),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border, width: 1)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isCompactTablet = constraints.maxWidth < 660;
          final hasLargeText =
              MediaQuery.textScalerOf(context).scale(11) > 13.5;
          final showPrinterLabel = !isCompactTablet && !hasLargeText;

          return Row(
            children: [
              if (!context.isTablet) ...[
                const AppHamburgerButton(size: 48),
                const SizedBox(width: 12),
              ],
              const Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: DashboardCashRegisterChip(),
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: () => context.push('/settings'),
                borderRadius: BorderRadius.circular(AppTheme.radiusFull),
                child: Container(
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  padding: EdgeInsets.symmetric(
                    horizontal: isCompactTablet ? 8 : 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: hasPrinter
                        ? AppColors.infoSurface
                        : AppColors.surfaceMuted,
                    borderRadius: BorderRadius.circular(AppTheme.radiusFull),
                    border: hasPrinter
                        ? null
                        : Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.print_rounded,
                        size: 16,
                        color: hasPrinter
                            ? AppColors.onInfoSurface
                            : AppColors.textSecondary,
                      ),
                      if (showPrinterLabel) ...[
                        const SizedBox(width: 6),
                        Text(
                          printerLabel,
                          style: (labelStyle ?? const TextStyle(fontSize: 12))
                              .copyWith(
                                fontWeight: FontWeight.w600,
                                color: hasPrinter
                                    ? AppColors.onInfoSurface
                                    : AppColors.textSecondary,
                              ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: () => context.push('/products'),
                borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: AppColors.surfaceMuted,
                    borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                    border: Border.all(color: AppColors.border),
                  ),
                  alignment: Alignment.center,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      const Icon(
                        Icons.notifications_none_rounded,
                        size: 20,
                        color: AppColors.textPrimary,
                      ),
                      if (lowStockCount > 0)
                        Positioned(
                          top: -2,
                          right: -2,
                          child: Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: AppColors.error,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
