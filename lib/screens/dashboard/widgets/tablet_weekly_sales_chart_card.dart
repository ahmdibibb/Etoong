import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/app_theme.dart';
import '../../../providers/transaction_provider.dart';
import '../../../utils/currency_formatter.dart';
import '../../../widgets/app_badge.dart';
import '../../../widgets/charts/app_line_chart.dart';

/// Kartu grafik tren penjualan 7 hari terakhir pada dashboard tablet.
///
/// Sumber data: `dailySalesProvider` (7 hari, urut naik, hari terakhir = hari
/// ini). Angka yang ditampilkan identik dengan kartu `RevenueChartSection`
/// versi ponsel karena keduanya membaca provider yang sama.
class TabletWeeklySalesChartCard extends ConsumerWidget {
  const TabletWeeklySalesChartCard({super.key, this.stretch = false});

  final bool stretch;

  static const List<String> _dayNames = [
    'Sen',
    'Sel',
    'Rab',
    'Kam',
    'Jum',
    'Sab',
    'Min',
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dailySalesAsync = ref.watch(dailySalesProvider);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: AppColors.cardDecoration(radius: AppTheme.radiusLg),
      child: dailySalesAsync.when(
        data: (rows) => _buildContent(context, rows),
        loading: () => const SizedBox(
          height: 260,
          child: Center(
            child: CircularProgressIndicator(
              color: AppColors.accent,
              strokeWidth: 2,
            ),
          ),
        ),
        error: (_, _) => SizedBox(
          height: 260,
          child: Center(
            child: Text(
              'Gagal memuat grafik penjualan',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContent(
    BuildContext context,
    List<Map<String, dynamic>> dailySales,
  ) {
    final textTheme = Theme.of(context).textTheme;
    final totals = dailySales
        .map((e) => (e['total'] as num?)?.toInt() ?? 0)
        .toList(growable: false);
    final weekTotal = totals.fold<int>(0, (sum, value) => sum + value);
    final hasData = totals.any((total) => total != 0);
    final daysCount = totals.isEmpty ? 1 : totals.length;
    final average = weekTotal ~/ daysCount;

    var bestIndex = 0;
    for (var i = 1; i < totals.length; i++) {
      if (totals[i] > totals[bestIndex]) bestIndex = i;
    }

    final xLabels = [for (final entry in dailySales) _labelFor(entry)];
    final chart = AppLineChart(
      series: [
        AppLineChartSeries(
          label: 'Penjualan bersih',
          values: [for (final value in totals) value.toDouble()],
        ),
      ],
      xLabels: xLabels,
      minHeight: 180,
      expand: stretch,
      highlightLastXLabel: true,
    );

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
                    'Tren Penjualan Bersih Mingguan',
                    style: textTheme.titleMedium,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Penjualan bersih 7 hari terakhir, tanpa pajak',
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: AppBadge(
                label: formatCurrency(weekTotal),
                tone: AppBadgeTone.info,
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        if (!hasData)
          _buildEmptyState(context)
        else if (stretch)
          Expanded(child: chart)
        else
          chart,
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: _buildFooterMetric(
                context,
                label: 'Rata-rata / hari',
                value: formatCurrency(average),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildFooterMetric(
                context,
                label: 'Hari terbaik',
                value: !hasData
                    ? '-'
                    : '${_labelFor(dailySales[bestIndex])} · '
                          '${formatCurrency(totals[bestIndex])}',
                alignEnd: true,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildFooterMetric(
    BuildContext context, {
    required String label,
    required String value,
    bool alignEnd = false,
  }) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: alignEnd
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: (textTheme.bodyMedium ?? const TextStyle(fontSize: 13))
              .copyWith(
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              )
              .tnum,
        ),
      ],
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    return Container(
      height: 180,
      alignment: Alignment.center,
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
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }

  /// Label hari singkat dari entri `{'date': 'yyyy-MM-dd', 'total': int}`.
  String _labelFor(Map<String, dynamic> entry) {
    final raw = entry['date'];
    if (raw is! String) return '';
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return '';
    return _dayNames[parsed.weekday - 1];
  }
}
