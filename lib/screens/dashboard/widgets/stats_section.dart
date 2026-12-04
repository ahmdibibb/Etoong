import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../config/app_theme.dart';
import '../../../config/permissions.dart';
import '../../../providers/product_provider.dart';
import '../../../providers/rbac_provider.dart';
import '../../../providers/transaction_provider.dart';
import '../../../utils/currency_formatter.dart';
import '../../../widgets/app_badge.dart';
import 'sales_void_note.dart';

class StatsSection extends ConsumerWidget {
  const StatsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final todayStatsAsync = ref.watch(todayStatsProvider);
    final productCountAsync = ref.watch(productCountProvider);
    final canSell = canWidget(ref, Perm.posSell);
    final stats = todayStatsAsync.asData?.value;
    final todayTotal = (stats?['total'] as num?)?.toInt();
    final todayGross = (stats?['gross'] as num?)?.toInt();
    final todayTax = (stats?['tax'] as num?)?.toInt();
    final txCount = (stats?['count'] as num?)?.toInt();
    final productCount = productCountAsync.asData?.value;
    final statusLabel = todayStatsAsync.isLoading
        ? 'Memuat'
        : todayStatsAsync.hasError
        ? 'Tidak tersedia'
        : 'Hari ini';
    final textTheme = Theme.of(context).textTheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: AppColors.cardDecoration(radius: AppTheme.radiusLg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: AppColors.surfaceMuted,
                        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                      ),
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.account_balance_wallet_rounded,
                        size: 16,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Penjualan Bersih Hari Ini',
                        style: (textTheme.bodySmall ??
                                const TextStyle(fontSize: 12))
                            .copyWith(
                              fontWeight: FontWeight.w600,
                              color: AppColors.textSecondary,
                            ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              AppBadge(
                label: statusLabel,
                showDot: true,
                compact: true,
                tone: todayStatsAsync.hasError || todayStatsAsync.isLoading
                    ? AppBadgeTone.neutral
                    : AppBadgeTone.success,
              ),
            ],
          ),
          const SizedBox(height: 12),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              todayTotal == null ? '—' : formatCurrency(todayTotal),
              style: AppTextStyles.priceLg
                  .copyWith(fontSize: 28, letterSpacing: -0.6)
                  .tnum,
            ),
          ),
          const SizedBox(height: 4),
          // Pajak bukan pendapatan, jadi penerimaan bruto ditulis terpisah.
          Text(
            todayGross == null || todayTax == null
                ? 'Penjualan bersih tanpa pajak'
                : 'Penjualan bersih tanpa pajak · bruto '
                      '${formatCurrency(todayGross)} termasuk pajak '
                      '${formatCurrency(todayTax)}',
            style: (textTheme.bodySmall ?? const TextStyle(fontSize: 12))
                .copyWith(color: AppColors.textSecondary)
                .tnum,
          ),
          SalesVoidNote(stats: stats),
          const SizedBox(height: 14),
          const Divider(height: 1, thickness: 1),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final txWidget = Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.receipt_long_rounded,
                    size: 16,
                    color: AppColors.textSecondary,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          txCount == null ? '—' : '$txCount Pesanan',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: (textTheme.labelSmall ??
                                  const TextStyle(fontSize: 12))
                              .copyWith(
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              )
                              .tnum,
                        ),
                        Text(
                          'Selesai Hari Ini',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodySmall?.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );

              final catWidget = Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.inventory_2_rounded,
                    size: 16,
                    color: AppColors.textSecondary,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          productCount == null ? '—' : '$productCount Produk',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: (textTheme.labelSmall ??
                                  const TextStyle(fontSize: 12))
                              .copyWith(
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              )
                              .tnum,
                        ),
                        Text(
                          'Katalog Aktif',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodySmall?.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );

              final posButton = canSell
                  ? FilledButton.icon(
                      onPressed: () => context.push('/pos'),
                      icon: const Icon(Icons.point_of_sale_rounded, size: 16),
                      label: const Text('Kasir'),
                    )
                  : null;

              if (constraints.maxWidth < 400) {
                return Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  alignment: WrapAlignment.spaceBetween,
                  children: [txWidget, catWidget, ?posButton],
                );
              }

              return Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(child: txWidget),
                  const SizedBox(width: 8),
                  Expanded(child: catWidget),
                  if (posButton != null) ...[
                    const SizedBox(width: 8),
                    posButton,
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
