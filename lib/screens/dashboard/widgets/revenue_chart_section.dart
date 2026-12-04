import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/app_theme.dart';
import '../../../providers/transaction_provider.dart';
import '../../../utils/currency_formatter.dart';
import '../../../widgets/app_badge.dart';
import '../../../widgets/charts/app_line_chart.dart';

class RevenueChartSection extends ConsumerWidget {
  const RevenueChartSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dailySalesAsync = ref.watch(dailySalesProvider);

    return dailySalesAsync.when(
      data: (dailySales) => _buildCard(context, dailySales),
      loading: () => _buildStatusCard(context, 'Memuat grafik penjualan...'),
      error: (_, _) => _buildStatusCard(context, 'Gagal memuat grafik penjualan'),
    );
  }

  Widget _buildCard(
    BuildContext context,
    List<Map<String, dynamic>> dailySales,
  ) {
    final textTheme = Theme.of(context).textTheme;
    final total7Days = dailySales.fold<int>(
      0,
      (sum, e) => sum + ((e['total'] as num?)?.toInt() ?? 0),
    );

    final validDaysCount = dailySales.isEmpty ? 1 : dailySales.length;
    final avgDaily = total7Days ~/ validDaysCount;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: AppColors.cardDecoration(radius: AppTheme.radiusLg),
      child: Column(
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
                      'Tren Penjualan Bersih 7 Hari',
                      style: textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Total: ${formatCurrency(total7Days)} tanpa pajak',
                        style: (textTheme.bodySmall ??
                                const TextStyle(fontSize: 12))
                            .copyWith(color: AppColors.textSecondary)
                            .tnum,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const AppBadge(
                      label: 'Rata-rata',
                      tone: AppBadgeTone.neutral,
                      compact: true,
                    ),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        '${formatCurrency(avgDaily)}/hari',
                        style: (textTheme.bodySmall ??
                                const TextStyle(fontSize: 12))
                            .copyWith(
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            )
                            .tnum,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          if (dailySales.isEmpty ||
              total7Days == 0 &&
                  dailySales.every((e) => (e['total'] ?? 0) == 0))
            Container(
              constraints: const BoxConstraints(minHeight: 140),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.show_chart_rounded,
                    size: 28,
                    color: AppColors.chartMuted,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Belum ada transaksi dalam 7 hari terakhir',
                    textAlign: TextAlign.center,
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            )
          else
            _buildLineChart(dailySales),
        ],
      ),
    );
  }

  Widget _buildLineChart(List<Map<String, dynamic>> dailySales) {
    const days = ['Min', 'Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab'];
    final values = <double>[];
    final dayLabels = <String>[];

    for (final row in dailySales) {
      values.add(((row['total'] as num?)?.toInt() ?? 0).toDouble());
      final date = DateTime.parse(row['date'] as String);
      dayLabels.add(days[date.weekday % 7]);
    }

    return AppLineChart(
      series: [
        AppLineChartSeries(label: 'Penjualan bersih', values: values),
      ],
      xLabels: dayLabels,
      minHeight: 155,
      highlightLastXLabel: true,
    );
  }

  Widget _buildStatusCard(BuildContext context, String message) {
    return Container(
      height: 200,
      width: double.infinity,
      decoration: AppColors.cardDecoration(radius: AppTheme.radiusLg),
      child: Center(
        child: Text(
          message,
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
        ),
      ),
    );
  }
}
