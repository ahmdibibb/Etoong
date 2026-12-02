import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';
import '../../../models/financial_report.dart';
import '../../../utils/currency_formatter.dart';
import '../../../utils/date_format.dart';
import '../../../widgets/signed_sales_chart_scale.dart';

class ReportRevenueChart extends StatelessWidget {
  const ReportRevenueChart({
    super.key,
    required this.report,
    this.chartHeight = 180,
  });

  static const incomeColor = Color(0xFF166534);
  static const expenseColor = AppColors.errorText;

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

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: AppColors.cardDecoration(radius: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Tren pemasukan dan pengeluaran',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(singleDay ? 'Per jam · WIB' : 'Per tanggal · WIB'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 16,
              runSpacing: 8,
              children: [
                const _Legend('Pemasukan (penjualan bersih)', incomeColor),
                if (!singleDay)
                  const _Legend('Pengeluaran', expenseColor, dashed: true),
              ],
            ),
            const SizedBox(height: 16),
            if (points.isEmpty)
              const Text('Tidak ada data untuk digrafikkan')
            else
              SizedBox(
                height: chartHeight,
                child: _chart(context, points, singleDay),
              ),
            if (singleDay) ...[
              const SizedBox(height: 12),
              Text(
                'Total pengeluaran ${AppDateFormat.dateShortId.format(report.meta.startDate)}: '
                '${formatCurrency(report.totals.expenses)}',
                style: const TextStyle(color: expenseColor),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _chart(
    BuildContext context,
    List<({String label, String axis, int income, int expenses})> points,
    bool singleDay,
  ) {
    final income = [
      for (final (i, point) in points.indexed)
        FlSpot(i.toDouble(), point.income.toDouble()),
    ];
    final expenses = [
      if (!singleDay)
        for (final (i, point) in points.indexed)
          FlSpot(i.toDouble(), point.expenses.toDouble()),
    ];
    final scale = SignedSalesChartScale([
      for (final spot in income) spot.y,
      for (final spot in expenses) spot.y,
    ]);
    return LineChart(
      LineChartData(
        minX: -0.5,
        maxX: points.length - 0.5,
        minY: scale.minY,
        maxY: scale.maxY,
        extraLinesData: SignedSalesChartScale.zeroLine,
        clipData: const FlClipData.all(),
        gridData: FlGridData(
          drawVerticalLine: false,
          horizontalInterval: scale.interval,
          getDrawingHorizontalLine: (_) =>
              const FlLine(color: AppColors.border, strokeWidth: 1),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          rightTitles: const AxisTitles(),
          topTitles: const AxisTitles(),
          leftTitles: scale.amountTitles(context),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              interval: 1,
              reservedSize: MediaQuery.textScalerOf(context).scale(13) + 8,
              getTitlesWidget: (value, meta) {
                final index = value.toInt();
                if (value != index ||
                    index < 0 ||
                    index >= points.length ||
                    !showSalesDayLabel(context, meta, index, points.length)) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    points[index].axis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            fitInsideHorizontally: true,
            fitInsideVertically: true,
            getTooltipColor: (_) => Colors.white,
            tooltipBorder: const BorderSide(color: AppColors.border),
            getTooltipItems: (touched) => [
              for (final spot in touched)
                LineTooltipItem(
                  '${points[spot.spotIndex].label}\n'
                  '${spot.barIndex == 0 ? 'Pemasukan' : 'Pengeluaran'} ${formatCurrency(spot.y.toInt())}',
                  TextStyle(
                    color: spot.barIndex == 0 ? incomeColor : expenseColor,
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                ),
            ],
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: income,
            color: incomeColor,
            barWidth: 2.5,
            dotData: FlDotData(show: points.length <= 31),
          ),
          if (!singleDay)
            LineChartBarData(
              spots: expenses,
              color: expenseColor,
              dashArray: [6, 4],
              barWidth: 2.5,
              dotData: const FlDotData(show: false),
            ),
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend(this.label, this.color, {this.dashed = false});

  final String label;
  final Color color;
  final bool dashed;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (dashed)
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < 3; i++)
                  Container(
                    width: 5,
                    height: 3,
                    margin: const EdgeInsets.only(right: 2),
                    color: color,
                  ),
              ],
            ),
          )
        else
          Container(
            width: 21,
            height: 3,
            margin: const EdgeInsets.only(right: 6),
            color: color,
          ),
        Flexible(
          child: Text(label, style: TextStyle(color: color)),
        ),
      ],
    );
  }
}
