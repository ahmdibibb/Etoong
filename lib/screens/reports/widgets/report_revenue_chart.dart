import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../config/luxury_theme.dart';
import '../../../providers/report_provider.dart';
import '../../../utils/currency_formatter.dart';

class ReportRevenueChart extends StatelessWidget {
  final ReportData report;
  final ReportPeriod period;

  const ReportRevenueChart({super.key, required this.report, required this.period});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Tren Pendapatan',
          style: GoogleFonts.playfairDisplay(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: LuxTheme.goldBase,
          ),
        ),
        const SizedBox(height: 24),
        SizedBox(
          height: 200,
          child: _buildLineChart(),
        ),
      ],
    );
  }

  Widget _buildLineChart() {
    final Map<String, int> totals = {};
    List<String> labels = [];

    if (period == ReportPeriod.daily) {
      if (report.transactions.isEmpty) {
        labels = List.generate(24, (i) => i.toString());
      } else {
        int minHour = 23;
        int maxHour = 0;
        for (var tx in report.transactions) {
          final hour = tx.createdAt.toLocal().hour;
          if (hour < minHour) minHour = hour;
          if (hour > maxHour) maxHour = hour;
        }
        // Berikan padding 1 jam di kiri & kanan jika memungkinkan agar diagram lebih luwes
        minHour = minHour > 0 ? minHour - 1 : 0;
        maxHour = maxHour < 23 ? maxHour + 1 : 23;

        for (int i = minHour; i <= maxHour; i++) {
          labels.add(i.toString());
        }
      }

      for (var tx in report.transactions) {
        final hour = tx.createdAt.toLocal().hour;
        final label = hour.toString();
        if (labels.contains(label)) {
          totals[label] = ((totals[label] ?? 0) + tx.totalAmount).toInt();
        }
      }
    } else if (period == ReportPeriod.monthly) {
      final daysInMonth = DateTime(report.startDate.year, report.startDate.month + 1, 0).day;
      for (int i = 1; i <= daysInMonth; i++) { // Termasuk genap
        labels.add(i.toString());
      }
      for (var tx in report.transactions) {
        final day = tx.createdAt.toLocal().day.toString();
        if (labels.contains(day)) {
          totals[day] = ((totals[day] ?? 0) + tx.totalAmount).toInt();
        }
      }
    } else if (period == ReportPeriod.weekly) {
      labels = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];
      for (var tx in report.transactions) {
        final dayIndex = tx.createdAt.toLocal().weekday - 1;
        final label = labels[dayIndex];
        totals[label] = ((totals[label] ?? 0) + tx.totalAmount).toInt();
      }
    } else {
      final days = report.endDate.difference(report.startDate).inDays + 1;
      if (days <= 14) {
        for (int i = 0; i < days; i++) {
          final d = report.startDate.add(Duration(days: i));
          labels.add('${d.day}/${d.month}');
        }
        for (var tx in report.transactions) {
          final d = tx.createdAt.toLocal();
          final label = '${d.day}/${d.month}';
          totals[label] = ((totals[label] ?? 0) + tx.totalAmount).toInt();
        }
      } else {
        labels = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];
        for (var tx in report.transactions) {
          final dayIndex = tx.createdAt.toLocal().weekday - 1;
          final label = labels[dayIndex];
          totals[label] = ((totals[label] ?? 0) + tx.totalAmount).toInt();
        }
      }
    }

    final spots = <FlSpot>[];
    double maxVal = 0;

    for (int i = 0; i < labels.length; i++) {
      final label = labels[i];
      final val = (totals[label] ?? 0).toDouble();
      spots.add(FlSpot(i.toDouble(), val));
      if (val > maxVal) maxVal = val;
    }

    final maxY = maxVal == 0 ? 100000.0 : maxVal * 1.3;

    return LineChart(
      LineChartData(
        minY: 0,
        maxY: maxY,
        clipData: const FlClipData.none(),
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: maxY == 0 ? 1 : maxY / 4,
          getDrawingHorizontalLine: (value) {
            return FlLine(
              color: LuxTheme.border.withValues(alpha: 0.5),
              strokeWidth: 1,
              dashArray: [4, 4],
            );
          },
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              interval: 1,
              reservedSize: 36,
              getTitlesWidget: (value, meta) {
                if (value % 1 != 0) return const SizedBox.shrink();
                
                final idx = value.toInt();
                if (idx < 0 || idx >= labels.length) return const SizedBox.shrink();
                
                // Mencegah label saling bertumpuk di mode bulanan (sembunyikan angka genap dari tulisan sumbu X)
                if (period == ReportPeriod.monthly && idx % 2 != 0) {
                  return const SizedBox.shrink();
                }

                return Padding(
                  padding: const EdgeInsets.only(top: 12.0),
                  child: Text(
                    labels[idx],
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                      color: LuxTheme.textSecondary,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => LuxTheme.bgDark,
            tooltipBorder: const BorderSide(color: LuxTheme.goldBase, width: 0.5),
            getTooltipItems: (touchedSpots) {
              return touchedSpots.map((spot) {
                return LineTooltipItem(
                  formatCurrency(spot.y.toInt()),
                  const TextStyle(
                    color: LuxTheme.goldLight,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                );
              }).toList();
            },
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: true,
            curveSmoothness: 0.3,
            color: LuxTheme.goldBase,
            barWidth: 2,
            isStrokeCapRound: true,
            dotData: FlDotData(
              show: true,
              getDotPainter: (spot, percent, barData, index) {
                return FlDotCirclePainter(
                  radius: 3,
                  color: LuxTheme.goldLight,
                  strokeWidth: 2,
                  strokeColor: LuxTheme.bg,
                );
              },
            ),
            belowBarData: BarAreaData(
              show: true,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  LuxTheme.goldBase.withValues(alpha: 0.3),
                  LuxTheme.goldBase.withValues(alpha: 0.0),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
