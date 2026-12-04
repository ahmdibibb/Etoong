import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';
import '../../../models/financial_report.dart';
import '../../../utils/currency_formatter.dart';
import '../../../utils/date_format.dart';
import '../../../widgets/charts/app_line_chart.dart';

class ReportRevenueChart extends StatelessWidget {
  const ReportRevenueChart({
    super.key,
    required this.report,
    this.chartHeight = 180,
  });

  static const incomeColor = AppColors.accent;
  static const expenseColor = AppColors.chartSeries2;

  final FinancialReport report;
  final double chartHeight;

  @override
  Widget build(BuildContext context) {
    final singleDay = report.meta.days == 1;
    final points = singleDay
        ? [
            for (final row in report.hourly)
              (
                label: '${row.hour.toString().padLeft(2, '0')}:00 WIB',
                axis: '${row.hour}',
                income: row.netSales,
                expenses: 0,
              ),
          ]
        : [
            for (final row in report.daily)
              (
                label: AppDateFormat.dateShortId.format(row.date),
                axis: '${row.date.day}',
                income: row.netSales,
                expenses: row.expenses,
              ),
          ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: AppColors.cardDecoration(radius: AppTheme.radiusLg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Tren pemasukan dan pengeluaran',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Text(
            singleDay ? 'Per jam · WIB' : 'Per tanggal · WIB',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 12),
          if (points.isEmpty)
            const Text('Tidak ada data untuk digrafikkan')
          else
            AppLineChart(
              minHeight: chartHeight,
              xLabels: [for (final p in points) p.axis],
              tooltipLabels: [for (final p in points) p.label],
              series: [
                AppLineChartSeries(
                  label: 'Pemasukan (penjualan bersih)',
                  color: incomeColor,
                  values: [for (final p in points) p.income.toDouble()],
                ),
                if (!singleDay)
                  AppLineChartSeries(
                    label: 'Pengeluaran',
                    color: expenseColor,
                    dashArray: const [6, 4],
                    values: [for (final p in points) p.expenses.toDouble()],
                  ),
              ],
            ),
          if (singleDay) ...[
            const SizedBox(height: 12),
            Text(
              'Total pengeluaran ${AppDateFormat.dateShortId.format(report.meta.startDate)}: '
              '${formatCurrency(report.totals.expenses)}',
              style: (Theme.of(context).textTheme.bodySmall ??
                      const TextStyle(fontSize: 12))
                  .copyWith(
                    color: AppColors.onErrorSurface,
                    fontWeight: FontWeight.w600,
                  )
                  .tnum,
            ),
          ],
        ],
      ),
    );
  }
}
