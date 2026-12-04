import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../config/app_theme.dart';
import '../../../models/transaction.dart';
import '../../../providers/transaction_provider.dart';
import '../../../utils/currency_formatter.dart';
import '../../../utils/date_format.dart';
import '../../../utils/date_range.dart';
import '../../../widgets/app_badge.dart';
import 'transaction_detail_sheet.dart';

/// Daftar transaksi terbaru pada dashboard tablet.
class TabletRecentTransactionsCard extends ConsumerWidget {
  const TabletRecentTransactionsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recentTxAsync = ref.watch(recentTransactionsProvider);
    final textTheme = Theme.of(context).textTheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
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
                    const Icon(
                      Icons.history_rounded,
                      size: 20,
                      color: AppColors.accent,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Transaksi Terbaru',
                        style: textTheme.titleMedium,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: () => context.push('/all-transactions'),
                child: const Text('Lihat Semua'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          recentTxAsync.when(
            data: (transactions) {
              if (transactions.isEmpty) {
                return Container(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  alignment: Alignment.center,
                  child: Column(
                    children: [
                      const Icon(
                        Icons.receipt_long_outlined,
                        size: 32,
                        color: AppColors.border,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Belum ada transaksi hari ini',
                        style: textTheme.bodySmall?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                );
              }

              final displayList = transactions.take(4).toList();
              return Column(
                children: displayList
                    .map((tx) => _buildTransactionItem(context, tx))
                    .toList(),
              );
            },
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(
                child: CircularProgressIndicator(
                  color: AppColors.accent,
                  strokeWidth: 2,
                ),
              ),
            ),
            error: (_, _) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: Text(
                  'Gagal memuat transaksi',
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTransactionItem(BuildContext context, Transaction tx) {
    final methodLower = tx.paymentMethod.toLowerCase();
    final isQris = methodLower.contains('qris');
    final createdAtJakarta = DateRange.toJakarta(tx.createdAt);
    final timeStr = AppDateFormat.timeHm.format(createdAtJakarta);
    final itemCount = tx.items.fold<int>(0, (sum, item) => sum + item.quantity);
    final textTheme = Theme.of(context).textTheme;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Text(
                      tx.invoiceNumber,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: (textTheme.bodyMedium ??
                              const TextStyle(fontSize: 13))
                          .copyWith(
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          )
                          .tnum,
                    ),
                    AppBadge(
                      label: tx.paymentMethod,
                      tone: isQris ? AppBadgeTone.success : AppBadgeTone.info,
                      compact: true,
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  children: [
                    Text(
                      '$timeStr WIB',
                      style: (textTheme.bodySmall ??
                              const TextStyle(fontSize: 12))
                          .copyWith(color: AppColors.textSecondary)
                          .tnum,
                    ),
                    Text(
                      '•',
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                    Text(
                      itemCount > 0 ? '$itemCount Items' : 'Pesanan',
                      style: (textTheme.bodySmall ??
                              const TextStyle(fontSize: 12))
                          .copyWith(color: AppColors.textSecondary)
                          .tnum,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      formatCurrency(tx.totalAmount),
                      style: (textTheme.bodyMedium ??
                              const TextStyle(fontSize: 14))
                          .copyWith(
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          )
                          .tnum,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  onPressed: () => TransactionDetailSheet.show(context, tx),
                  tooltip: 'Detail transaksi',
                  style: IconButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    padding: EdgeInsets.zero,
                  ),
                  icon: Container(
                    width: 32,
                    height: 32,
                    decoration: AppColors.cardDecoration(
                      radius: AppTheme.radiusSm,
                    ),
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.receipt_outlined,
                      size: 16,
                      color: AppColors.accent,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
