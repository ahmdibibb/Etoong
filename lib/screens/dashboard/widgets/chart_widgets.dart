import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../config/app_theme.dart';
import '../../../utils/currency_formatter.dart';

class SalesBarChart extends StatelessWidget {
  final List<Map<String, dynamic>> dailySales;

  const SalesBarChart({super.key, required this.dailySales});

  @override
  Widget build(BuildContext context) {
    final maxSales = dailySales
        .map((e) => (e['total'] as int).toDouble())
        .fold(0.0, (a, b) => a > b ? a : b);
    final maxY = maxSales == 0 ? 100000.0 : maxSales * 1.3;

    return Container(
      padding: const EdgeInsets.all(AppTheme.spacingMd),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        border: Border.all(color: AppTheme.border),
        boxShadow: AppTheme.shadowSm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Penjualan 7 Hari Terakhir',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: AppTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 200,
            child: BarChart(
              BarChartData(
                alignment: BarChartAlignment.spaceAround,
                maxY: maxY,
                barTouchData: BarTouchData(
                  enabled: true,
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipItem: (group, groupIndex, rod, rodIndex) {
                      return BarTooltipItem(
                        formatCurrency(rod.toY.toInt()),
                        const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      );
                    },
                  ),
                ),
                titlesData: FlTitlesData(
                  show: true,
                  rightTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  topTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  leftTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      getTitlesWidget: (value, meta) {
                        final index = value.toInt();
                        if (index < 0 || index >= dailySales.length) {
                          return const SizedBox.shrink();
                        }
                        final date = dailySales[index]['date'] as String;
                        final parsed = DateTime.parse(date);
                        return Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            DateFormat('E').format(parsed),
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppTheme.textMuted,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                borderData: FlBorderData(show: false),
                gridData: FlGridData(
                  show: true,
                  horizontalInterval: maxY / 4,
                  drawVerticalLine: false,
                  getDrawingHorizontalLine: (value) {
                    return FlLine(
                      color: AppTheme.border,
                      strokeWidth: 1,
                      dashArray: [5, 5],
                    );
                  },
                ),
                barGroups: List.generate(dailySales.length, (index) {
                  final total = (dailySales[index]['total'] as int).toDouble();
                  return BarChartGroupData(
                    x: index,
                    barRods: [
                      BarChartRodData(
                        toY: total,
                        color: AppTheme.primary,
                        width: 28,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(6),
                        ),
                        backDrawRodData: BackgroundBarChartRodData(
                          show: true,
                          toY: maxY,
                          color: AppTheme.primarySurface.withValues(alpha: 0.3),
                        ),
                      ),
                    ],
                  );
                }),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class PaymentMethodPieChart extends StatelessWidget {
  final double cashPercentage;
  final double edcPercentage;
  final double transferPercentage;
  final int cashTotal;
  final int edcTotal;
  final int transferTotal;

  const PaymentMethodPieChart({
    super.key,
    required this.cashPercentage,
    required this.edcPercentage,
    required this.transferPercentage,
    required this.cashTotal,
    required this.edcTotal,
    required this.transferTotal,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppTheme.spacingMd),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        boxShadow: AppTheme.shadowSm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Metode Pembayaran',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: AppTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 160,
            child: Row(
              children: [
                Expanded(
                  child: PieChart(
                    PieChartData(
                      sectionsSpace: 3,
                      centerSpaceRadius: 35,
                      sections: [
                        PieChartSectionData(
                          value:
                              cashPercentage == 0 &&
                                  edcPercentage == 0 &&
                                  transferPercentage == 0
                              ? 1
                              : cashPercentage,
                          color: AppTheme.primary,
                          title: cashPercentage > 0
                              ? '${cashPercentage.toStringAsFixed(0)}%'
                              : '',
                          radius: 40,
                          titleStyle: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                        PieChartSectionData(
                          value:
                              cashPercentage == 0 &&
                                  edcPercentage == 0 &&
                                  transferPercentage == 0
                              ? 1
                              : edcPercentage,
                          color: AppTheme.chartSecondary,
                          title: edcPercentage > 0
                              ? '${edcPercentage.toStringAsFixed(0)}%'
                              : '',
                          radius: 40,
                          titleStyle: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                        PieChartSectionData(
                          value:
                              cashPercentage == 0 &&
                                  edcPercentage == 0 &&
                                  transferPercentage == 0
                              ? 1
                              : transferPercentage,
                          color: const Color(0xFFA855F7), // Purple for Transfer
                          title: transferPercentage > 0
                              ? '${transferPercentage.toStringAsFixed(0)}%'
                              : '',
                          radius: 40,
                          titleStyle: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _legendItem(
                      'Tunai',
                      AppTheme.primary,
                      formatCurrency(cashTotal),
                    ),
                    const SizedBox(height: 8),
                    _legendItem(
                      'EDC',
                      AppTheme.chartSecondary,
                      formatCurrency(edcTotal),
                    ),
                    const SizedBox(height: 8),
                    _legendItem(
                      'Transfer',
                      const Color(0xFFA855F7),
                      formatCurrency(transferTotal),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _legendItem(String label, Color color, String value) {
    return Row(
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: AppTheme.textPrimary,
              ),
            ),
            Text(
              value,
              style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
            ),
          ],
        ),
      ],
    );
  }
}
