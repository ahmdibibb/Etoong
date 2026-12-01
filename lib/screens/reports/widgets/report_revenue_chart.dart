import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../config/app_theme.dart';
import '../../../models/financial_report.dart';
import '../../../utils/currency_formatter.dart';
import '../../../utils/date_format.dart';
import '../../../widgets/signed_sales_chart_scale.dart';

/// Grafik tren pendapatan.
///
/// Titik grafik dibaca langsung dari deret server: `hourly` untuk rentang satu
/// hari, `daily` untuk rentang lainnya. Tidak ada penjumlahan ulang transaksi
/// di perangkat, sehingga bentuk grafik dan total di kartu ringkasan selalu
/// memakai angka yang sama.
class ReportRevenueChart extends StatelessWidget {
  final FinancialReport report;

  /// Tinggi area grafik; di tablet dinaikkan agar garis tren terbaca dari jauh.
  final double chartHeight;

  const ReportRevenueChart({
    super.key,
    required this.report,
    this.chartHeight = 180,
  });

  @override
  Widget build(BuildContext context) {
    final series = _series();
    final average = report.meta.days > 0
        ? (report.totals.netSales / report.meta.days).round()
        : 0;
    final hasData = series.any((point) => point.value != 0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  'Tren Pendapatan',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0F172A),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    'Rata-rata: ${formatCurrency(average)}',
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: AppColors.inkMuted,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: AppColors.cardDecoration(radius: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        _subtitle(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.inkMuted,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Legenda mengecil sebelum mendorong subjudul keluar layar.
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Row(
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
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                SizedBox(
                  height: chartHeight,
                  child: hasData
                      ? _buildLineChart(context, series)
                      : _buildEmptyChart(),
                ),
                const SizedBox(height: 14),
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
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.lightbulb_outline_rounded,
                        size: 18,
                        color: AppColors.accent,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _insight(hasData),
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

  String _subtitle() {
    if (report.usesHourlySeries) return 'Per jam · Asia/Jakarta';
    if (report.meta.days == 1) return 'Satu hari';
    return '${report.meta.days} hari · Asia/Jakarta';
  }

  String _insight(bool hasData) {
    if (!hasData) {
      return 'Belum ada penjualan tercatat pada periode ini.';
    }
    final net = formatCurrency(report.totals.netSales);
    final count = report.totals.transactionCount;
    return 'Penjualan bersih $net dari $count transaksi pada periode ini.';
  }

  /// Deret titik grafik dari server. Nilai yang dipakai adalah penjualan
  /// bersih (`sales_revenue`), sama dengan kartu ringkasan.
  List<_ChartPoint> _series() {
    if (report.usesHourlySeries) {
      return report.hourly
          .map(
            (row) => _ChartPoint(
              label: '${row.hour.toString().padLeft(2, '0')}:00',
              axisLabel: row.hour.toString(),
              value: row.netSales,
            ),
          )
          .toList(growable: false);
    }

    final daily = report.daily;
    final isWeekly = report.meta.days == 7;
    return daily
        .map(
          (row) => _ChartPoint(
            label: AppDateFormat.dateShortId.format(row.date),
            axisLabel: isWeekly
                ? _dayShort(row.date.weekday)
                : '${row.date.day}',
            value: row.netSales,
          ),
        )
        .toList(growable: false);
  }

  static String _dayShort(int weekday) {
    const names = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];
    final index = (weekday - 1).clamp(0, 6);
    return names[index];
  }

  Widget _buildEmptyChart() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.show_chart_rounded,
            size: 32,
            color: AppColors.inkMuted,
          ),
          const SizedBox(height: 8),
          Text(
            'Tidak ada data untuk digrafikkan',
            style: GoogleFonts.inter(fontSize: 12, color: AppColors.inkMuted),
          ),
        ],
      ),
    );
  }

  Widget _buildLineChart(BuildContext context, List<_ChartPoint> series) {
    final spots = <FlSpot>[];
    var maxVal = 0.0;
    var peakIndex = -1;

    for (var index = 0; index < series.length; index++) {
      final value = series[index].value.toDouble();
      spots.add(FlSpot(index.toDouble(), value));
      if (value > maxVal) {
        maxVal = value;
        peakIndex = index;
      }
    }

    final scale = SignedSalesChartScale(spots.map((spot) => spot.y));
    final labelStep = _labelStep(series.length);

    return LineChart(
      LineChartData(
        minX: -0.5,
        maxX: spots.last.x + 0.5,
        minY: scale.minY,
        maxY: scale.maxY,
        extraLinesData: SignedSalesChartScale.zeroLine,
        clipData: const FlClipData.all(),
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: scale.interval,
          getDrawingHorizontalLine: (value) => FlLine(
            color: AppColors.border.withValues(alpha: 0.7),
            strokeWidth: 1,
            dashArray: [4, 4],
          ),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          leftTitles: scale.amountTitles(context),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              interval: 1,
              reservedSize: 30,
              getTitlesWidget: (value, meta) {
                if (value % 1 != 0) return const SizedBox.shrink();
                final index = value.toInt();
                if (index < 0 || index >= series.length) {
                  return const SizedBox.shrink();
                }
                if (!showSalesDayLabel(
                  context,
                  meta,
                  index,
                  series.length,
                  minStep: labelStep,
                )) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    series[index].axisLabel,
                    style: GoogleFonts.inter(
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                      color: index == peakIndex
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
            fitInsideHorizontally: true,
            fitInsideVertically: true,
            getTooltipColor: (_) => Colors.white,
            tooltipBorder: const BorderSide(color: AppColors.border),
            tooltipPadding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 6,
            ),
            getTooltipItems: (touchedSpots) {
              return touchedSpots.map((spot) {
                final index = spot.x.toInt();
                final label = index >= 0 && index < series.length
                    ? series[index].label
                    : '';
                return LineTooltipItem(
                  '$label\n${formatCurrency(spot.y.toInt())}',
                  GoogleFonts.inter(
                    color: AppColors.ink,
                    fontSize: 11.5,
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
            color: AppColors.accent,
            barWidth: 2.5,
            isStrokeCapRound: true,
            dotData: FlDotData(
              show: series.length <= 32,
              getDotPainter: (spot, percent, barData, index) {
                final isPeak = index == peakIndex && spot.y > 0;
                return FlDotCirclePainter(
                  radius: isPeak ? 4.5 : 3,
                  color: isPeak ? AppColors.accent : AppColors.accentLight,
                  strokeWidth: 2,
                  strokeColor: Colors.white,
                );
              },
            ),
            belowBarData: BarAreaData(
              show: !scale.hasNegative,
              applyCutOffY: true,
              cutOffY: 0,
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

  /// Jarak label sumbu-X supaya tidak bertumpuk pada layar sempit.
  static int _labelStep(int length) {
    if (length <= 8) return 1;
    if (length <= 12) return 2;
    if (length <= 24) return 3;
    if (length <= 62) return 5;
    return 14;
  }
}

class _ChartPoint {
  const _ChartPoint({
    required this.label,
    required this.axisLabel,
    required this.value,
  });

  /// Label lengkap untuk tooltip.
  final String label;

  /// Label pendek pada sumbu-X.
  final String axisLabel;
  final int value;
}
