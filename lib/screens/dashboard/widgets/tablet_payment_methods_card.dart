import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/app_theme.dart';
import '../../../providers/transaction_provider.dart';
import '../../../utils/currency_formatter.dart';
import '../../../widgets/app_badge.dart';

/// Distribusi metode pembayaran hari ini pada dashboard tablet.
class TabletPaymentMethodsCard extends ConsumerWidget {
  const TabletPaymentMethodsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recentTxAsync = ref.watch(recentTransactionsProvider);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: AppColors.cardDecoration(radius: AppTheme.radiusLg),
      child: recentTxAsync.when(
        data: (transactions) => _buildContent(context, transactions),
        loading: () => const SizedBox(
          height: 180,
          child: Center(
            child: CircularProgressIndicator(
              color: AppColors.accent,
              strokeWidth: 2,
            ),
          ),
        ),
        error: (_, _) => SizedBox(
          height: 180,
          child: Center(
            child: Text(
              'Gagal memuat metode pembayaran',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context, List<dynamic> transactions) {
    int cashTotal = 0;
    int qrisTotal = 0;
    int transferTotal = 0;

    for (final tx in transactions) {
      final method = (tx.paymentMethod as String).toLowerCase();
      final amount = (tx.totalAmount as num).toInt();
      if (method.contains('tunai') || method.contains('cash')) {
        cashTotal += amount;
      } else if (method.contains('qris')) {
        qrisTotal += amount;
      } else {
        transferTotal += amount;
      }
    }

    final total = cashTotal + qrisTotal + transferTotal;
    final cashPct = total > 0 ? (cashTotal / total * 100).round() : 0;
    final qrisPct = total > 0 ? (qrisTotal / total * 100).round() : 0;
    final transferPct = total > 0 ? (100 - cashPct - qrisPct).clamp(0, 100) : 0;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Metode Pembayaran Hari Ini',
                    style: textTheme.titleMedium,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Distribusi penerimaan berdasarkan kas masuk',
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            AppBadge(
              label: 'Total ${transactions.length} Transaksi',
              tone: AppBadgeTone.info,
            ),
          ],
        ),
        const SizedBox(height: 20),
        _buildMethodBar(
          context,
          title: 'Tunai (Cash)',
          amount: formatCurrency(cashTotal),
          percentage: cashPct,
          dotColor: AppColors.accent,
          barColor: AppColors.accent,
        ),
        const SizedBox(height: 14),
        _buildMethodBar(
          context,
          title: 'QRIS Dinamis',
          amount: formatCurrency(qrisTotal),
          percentage: qrisPct,
          dotColor: AppColors.primarySoft,
          barColor: AppColors.primarySoft,
        ),
        const SizedBox(height: 14),
        _buildMethodBar(
          context,
          title: 'Transfer Bank & Kartu Debit',
          amount: formatCurrency(transferTotal),
          percentage: transferPct,
          dotColor: AppColors.textSecondary,
          barColor: AppColors.textSecondary,
        ),
      ],
    );
  }

  Widget _buildMethodBar(
    BuildContext context, {
    required String title,
    required String amount,
    required int percentage,
    required Color dotColor,
    required Color barColor,
  }) {
    final progress = (percentage / 100.0).clamp(0.0, 1.0);
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: dotColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      title,
                      style: (textTheme.bodyMedium ??
                              const TextStyle(fontSize: 13))
                          .copyWith(
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  amount,
                  style: (textTheme.bodySmall ?? const TextStyle(fontSize: 12))
                      .copyWith(color: AppColors.textSecondary)
                      .tnum,
                ),
                const SizedBox(width: 8),
                Text(
                  '$percentage%',
                  style: (textTheme.bodySmall ?? const TextStyle(fontSize: 12))
                      .copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      )
                      .tnum,
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 6),
        Container(
          height: 8,
          width: double.infinity,
          decoration: BoxDecoration(
            color: AppColors.surfaceMuted,
            borderRadius: BorderRadius.circular(AppTheme.radiusFull),
          ),
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: progress > 0 ? progress : 0.005,
            child: Container(
              decoration: BoxDecoration(
                color: barColor,
                borderRadius: BorderRadius.circular(AppTheme.radiusFull),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
