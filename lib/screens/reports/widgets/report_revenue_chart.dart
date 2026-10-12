import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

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
            color: AppColors.goldBase,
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
      if (days <= 31) {
        // Case 1: <= 31 hari (Harian)
        for (int i = 0; i < days; i++) {
          final d = report.startDate.add(Duration(days: i));
          labels.add('${d.day}/${d.month}');
        }
        for (var tx in report.transactions) {
          final d = tx.createdAt.toLocal();
          final label = '${d.day}/${d.month}';
          if (labels.contains(label)) {
            totals[label] = ((totals[label] ?? 0) + tx.totalAmount).toInt();
          }
        }
      } else if (days <= 180) {
        // Case 2: 32 s/d 180 hari (Mingguan)
        final weeks = (days / 7).ceil();
        for (int i = 0; i < weeks; i++) {
          final d = report.startDate.add(Duration(days: i * 7));
          labels.add('${d.day}/${d.month}');
        }
        for (var tx in report.transactions) {
          final txDate = tx.createdAt.toLocal();
          final startMidnight = DateTime(report.startDate.year, report.startDate.month, report.startDate.day);
          final txMidnight = DateTime(txDate.year, txDate.month, txDate.day);
          final txDiffDays = txMidnight.difference(startMidnight).inDays;
          int weekIndex = (txDiffDays / 7).floor();
          if (weekIndex < 0) weekIndex = 0;
          if (weekIndex >= weeks) weekIndex = weeks - 1;
          
          final label = labels[weekIndex];
          totals[label] = ((totals[label] ?? 0) + tx.totalAmount).toInt();
        }
      } else {
        // Case 3: > 180 hari (Bulanan)
        var current = DateTime(report.startDate.year, report.startDate.month, 1);
        final end = DateTime(report.endDate.year, report.endDate.month, 1);
        final Map<String, String> monthKeysToLabels = {};
        
        while (current.isBefore(end) || current.isAtSameMomentAs(end)) {
          final label = DateFormat('MMM yy').format(current);
          final key = '${current.year}-${current.month}';
          labels.add(label);
          monthKeysToLabels[key] = label;
          current = DateTime(current.year, current.month + 1, 1);
        }
        
        for (var tx in report.transactions) {
          final txDate = tx.createdAt.toLocal();
          final key = '${txDate.year}-${txDate.month}';
          final label = monthKeysToLabels[key];
          if (label != null) {
            totals[label] = ((totals[label] ?? 0) + tx.totalAmount).toInt();
          }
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
              color: AppColors.border.withValues(alpha: 0.5),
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
              reservedSize: 44,
              getTitlesWidget: (value, meta) {
                if (value % 1 != 0) return const SizedBox.shrink();
                
                final idx = value.toInt();
                if (idx < 0 || idx >= labels.length) return const SizedBox.shrink();
                
                final isSlanted = period == ReportPeriod.custom || period == ReportPeriod.monthly;

                // Mencegah label saling bertumpuk di mode bulanan
                if (period == ReportPeriod.monthly && idx % 2 != 0) {
                  return const SizedBox.shrink();
                }
                // Mencegah label saling bertumpuk di mode custom date range
                if (period == ReportPeriod.custom) {
                  if (labels.length > 15 && idx % 2 != 0) {
                    return const SizedBox.shrink();
                  }
                }

                final textWidget = Text(
                  labels[idx],
                  style: const TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textSecondary,
                  ),
                );

                return Padding(
                  padding: const EdgeInsets.only(top: 10.0),
                  child: isSlanted
                      ? Transform.rotate(
                          angle: -0.4, // Miring miring ke kiri (~23 derajat)
                          child: textWidget,
                        )
                      : textWidget,
                );
              },
            ),
          ),
        ),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => AppColors.bgDark,
            tooltipBorder: const BorderSide(color: AppColors.goldBase, width: 0.5),
            getTooltipItems: (touchedSpots) {
              return touchedSpots.map((spot) {
                return LineTooltipItem(
                  formatCurrency(spot.y.toInt()),
                  const TextStyle(
                    color: AppColors.goldLight,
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
            color: AppColors.goldBase,
            barWidth: 2,
            isStrokeCapRound: true,
            dotData: FlDotData(
              show: true,
              getDotPainter: (spot, percent, barData, index) {
                return FlDotCirclePainter(
                  radius: 3,
                  color: AppColors.goldLight,
                  strokeWidth: 2,
                  strokeColor: AppColors.bg,
                );
              },
            ),
            belowBarData: BarAreaData(
              show: true,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  AppColors.goldBase.withValues(alpha: 0.3),
                  AppColors.goldBase.withValues(alpha: 0.0),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
