import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../../config/app_theme.dart';
import '../../../providers/report_provider.dart';
import '../../../utils/currency_formatter.dart';
import '../../../utils/date_format.dart';

class ReportRevenueChart extends StatelessWidget {
  final ReportData report;
  final ReportPeriod period;

  /// Tinggi area grafik; di tablet dinaikkan agar garis tren terbaca dari jauh.
  final double chartHeight;

  const ReportRevenueChart({
    super.key,
    required this.report,
    required this.period,
    this.chartHeight = 180,
  });

  @override
  Widget build(BuildContext context) {
    // Calculate average
    final daysCount = _getDaysCount();
    final avgDaily = daysCount > 0
        ? (report.totalSales / daysCount).round()
        : 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Section Header
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Tren Pendapatan',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0F172A),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Rata-rata: ${formatCurrency(avgDaily)}',
                style: GoogleFonts.inter(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: AppColors.inkMuted,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),

        // Chart Card
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: AppColors.cardDecoration(radius: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Subheader & Legend
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        _getPeriodSubtitle(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.inkMuted,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: AppColors.accentLight,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Tren',
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            color: AppColors.inkMuted,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: AppColors.accent,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Puncak',
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            color: AppColors.inkMuted,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Line Chart
                SizedBox(height: chartHeight, child: _buildLineChart()),

                const SizedBox(height: 14),

                // Insight Snippet (Gaya Kartu)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.accentContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.lightbulb_outline_rounded,
                        size: 18,
                        color: AppColors.accent,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _getInsightText(),
                          style: GoogleFonts.inter(
                            fontSize: 11.5,
                            color: AppColors.ink,
                            height: 1.3,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  int _getDaysCount() {
    switch (period) {
      case ReportPeriod.daily:
        return 1;
      case ReportPeriod.weekly:
        return 7;
      case ReportPeriod.monthly:
        return DateTime(report.endDate.year, report.endDate.month + 1, 0).day;
      case ReportPeriod.custom:
        return report.endDate.difference(report.startDate).inDays + 1;
    }
  }

  String _getPeriodSubtitle() {
    switch (period) {
      case ReportPeriod.daily:
        return 'Jam Operasional';
      case ReportPeriod.weekly:
        return '7 Hari Terakhir';
      case ReportPeriod.monthly:
        return AppDateFormat.monthYearId.format(report.endDate);
      case ReportPeriod.custom:
        return 'Rentang Terpilih';
    }
  }

  String _getInsightText() {
    if (report.transactions.isEmpty) {
      return 'Belum ada transaksi tercatat pada periode ini.';
    }
    return 'Total penjualan mencapai ${formatCurrency(report.totalSales)} dengan ${report.totalTransactions} transaksi berhasil.';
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
      final daysInMonth = DateTime(
        report.startDate.year,
        report.startDate.month + 1,
        0,
      ).day;
      for (int i = 1; i <= daysInMonth; i++) {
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
        final weeks = (days / 7).ceil();
        for (int i = 0; i < weeks; i++) {
          final d = report.startDate.add(Duration(days: i * 7));
          labels.add('${d.day}/${d.month}');
        }
        for (var tx in report.transactions) {
          final txDate = tx.createdAt.toLocal();
          final startMidnight = DateTime(
            report.startDate.year,
            report.startDate.month,
            report.startDate.day,
          );
          final txMidnight = DateTime(txDate.year, txDate.month, txDate.day);
          final txDiffDays = txMidnight.difference(startMidnight).inDays;
          int weekIndex = (txDiffDays / 7).floor();
          if (weekIndex < 0) weekIndex = 0;
          if (weekIndex >= weeks) weekIndex = weeks - 1;

          final label = labels[weekIndex];
          totals[label] = ((totals[label] ?? 0) + tx.totalAmount).toInt();
        }
      } else {
        var current = DateTime(
          report.startDate.year,
          report.startDate.month,
          1,
        );
        final end = DateTime(report.endDate.year, report.endDate.month, 1);
        final Map<String, String> monthKeysToLabels = {};

        while (current.isBefore(end) || current.isAtSameMomentAs(end)) {
          final label = DateFormat('MMM yy', 'id_ID').format(current);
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
    int peakIndex = -1;

    for (int i = 0; i < labels.length; i++) {
      final label = labels[i];
      final val = (totals[label] ?? 0).toDouble();
      spots.add(FlSpot(i.toDouble(), val));
      if (val > maxVal) {
        maxVal = val;
        peakIndex = i;
      }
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
              color: AppColors.border.withValues(alpha: 0.7),
              strokeWidth: 1,
              dashArray: [4, 4],
            );
          },
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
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
              interval: 1,
              reservedSize: 28,
              getTitlesWidget: (value, meta) {
                if (value % 1 != 0) return const SizedBox.shrink();

                final idx = value.toInt();
                if (idx < 0 || idx >= labels.length) {
                  return const SizedBox.shrink();
                }

                if (period == ReportPeriod.monthly && idx % 3 != 0) {
                  return const SizedBox.shrink();
                }
                if (period == ReportPeriod.custom &&
                    labels.length > 15 &&
                    idx % 3 != 0) {
                  return const SizedBox.shrink();
                }

                return Padding(
                  padding: const EdgeInsets.only(top: 8.0),
                  child: Text(
                    labels[idx],
                    style: GoogleFonts.inter(
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                      color: idx == peakIndex
                          ? AppColors.accent
                          : AppColors.inkMuted,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => Colors.white,
            tooltipBorder: const BorderSide(color: AppColors.border),
            tooltipPadding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 6,
            ),
            getTooltipItems: (touchedSpots) {
              return touchedSpots.map((spot) {
                return LineTooltipItem(
                  formatCurrency(spot.y.toInt()),
                  GoogleFonts.inter(
                    color: AppColors.ink,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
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
            color: AppColors.accent,
            barWidth: 2.5,
            isStrokeCapRound: true,
            dotData: FlDotData(
              show: true,
              getDotPainter: (spot, percent, barData, index) {
                final isPeak = index == peakIndex && spot.y > 0;
                return FlDotCirclePainter(
                  radius: isPeak ? 4.5 : 3,
                  color: isPeak
                      ? AppColors.accent
                      : AppColors.accentLight,
                  strokeWidth: 2,
                  strokeColor: Colors.white,
                );
              },
            ),
            belowBarData: BarAreaData(
              show: true,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  AppColors.accentLight.withValues(alpha: 0.25),
                  AppColors.accentLight.withValues(alpha: 0.0),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
