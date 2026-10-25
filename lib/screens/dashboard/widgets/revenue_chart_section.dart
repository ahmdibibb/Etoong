import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../config/luxury_theme.dart';
import '../../../providers/transaction_provider.dart';
import '../../../utils/currency_formatter.dart';

class RevenueChartSection extends ConsumerWidget {
  const RevenueChartSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dailySalesAsync = ref.watch(dailySalesProvider);

    return dailySalesAsync.when(
      data: (dailySales) => _buildCard(dailySales),
      loading: () => _buildLoadingCard(),
      error: (_, _) => _buildErrorCard(),
    );
  }

  Widget _buildCard(List<Map<String, dynamic>> dailySales) {
    // 7-day cumulative total
    final total7Days = dailySales.fold<int>(
      0,
      (sum, e) => sum + ((e['total'] as num?)?.toInt() ?? 0),
    );

    // Calculate diff between today and yesterday for the trend badge
    double percentDiff = 0.0;
    bool isUp = true;
    bool hasDiff = false;

    if (dailySales.length >= 2) {
      final today = ((dailySales.last['total'] as num?)?.toInt() ?? 0)
          .toDouble();
      final yesterday =
          ((dailySales[dailySales.length - 2]['total'] as num?)?.toInt() ?? 0)
              .toDouble();

      if (yesterday > 0) {
        final diff = today - yesterday;
        percentDiff = (diff / yesterday * 100).abs();
        isUp = diff >= 0;
        hasDiff = true;
      } else if (today > 0) {
        percentDiff = 100.0;
        isUp = true;
        hasDiff = true;
      }
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.stitchBorder),
        boxShadow: const [
          BoxShadow(
            color: Color(0x06000000),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ─── Header: Title & Total / Growth ───
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        'Tren Penjualan',
                        style: GoogleFonts.inter(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: AppColors.stitchTextDark,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF4F8FB),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          '7 Hari',
                          style: GoogleFonts.inter(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: AppColors.stitchTextMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Akumulasi omzet minggu ini',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      color: AppColors.stitchTextMuted,
                    ),
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    formatCurrency(total7Days),
                    style: GoogleFonts.inter(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.stitchPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  if (hasDiff)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isUp
                              ? Icons.trending_up_rounded
                              : Icons.trending_down_rounded,
                          size: 14,
                          color: isUp
                              ? AppColors.stitchPrimary
                              : AppColors.error,
                        ),
                        const SizedBox(width: 2),
                        Text(
                          '${isUp ? '+' : '-'}${percentDiff.toStringAsFixed(1)}%',
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: isUp
                                ? AppColors.stitchPrimary
                                : AppColors.error,
                          ),
                        ),
                      ],
                    )
                  else
                    Text(
                      '0.0%',
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: AppColors.stitchTextMuted,
                      ),
                    ),
                ],
              ),
            ],
          ),

          const SizedBox(height: 20),

          // ─── Line Chart Visualization ───
          if (dailySales.isEmpty)
            SizedBox(
              height: 150,
              child: Center(
                child: Text(
                  'Belum ada data penjualan',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: AppColors.stitchTextMuted,
                  ),
                ),
              ),
            )
          else
            _buildLineChart(dailySales),
        ],
      ),
    );
  }

  Widget _buildLineChart(List<Map<String, dynamic>> dailySales) {
    final spots = <FlSpot>[];
    double maxVal = 0;

    for (int i = 0; i < dailySales.length; i++) {
      final total = ((dailySales[i]['total'] as num?)?.toInt() ?? 0).toDouble();
      spots.add(FlSpot(i.toDouble(), total));
      if (total > maxVal) maxVal = total;
    }

    final maxY = maxVal == 0 ? 100000.0 : maxVal * 1.35;

    final dayLabels = dailySales.map((e) {
      final date = DateTime.parse(e['date'] as String);
      const days = ['Min', 'Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab'];
      return days[date.weekday % 7];
    }).toList();

    return SizedBox(
      height: 155,
      width: double.infinity,
      child: LineChart(
        LineChartData(
          minY: 0,
          maxY: maxY,
          clipData: const FlClipData.none(),
          gridData: const FlGridData(show: false),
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
                reservedSize: 32,
                getTitlesWidget: (value, meta) {
                  if (value % 1 != 0) return const SizedBox.shrink();
                  final idx = value.toInt();
                  if (idx < 0 || idx >= dayLabels.length) {
                    return const SizedBox.shrink();
                  }

                  final isToday = idx == dayLabels.length - 1;

                  return Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      dayLabels[idx],
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
                        color: isToday
                            ? AppColors.stitchPrimary
                            : AppColors.stitchTextMuted,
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
              tooltipBorder: const BorderSide(color: AppColors.stitchBorder),
              tooltipPadding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 6,
              ),
              getTooltipItems: (touchedSpots) {
                return touchedSpots.map((spot) {
                  return LineTooltipItem(
                    formatCurrency(spot.y.toInt()),
                    GoogleFonts.inter(
                      color: AppColors.stitchTextDark,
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
              curveSmoothness: 0.35,
              color: AppColors.stitchPrimary,
              barWidth: 2.5,
              isStrokeCapRound: true,
              dotData: FlDotData(
                show: true,
                getDotPainter: (spot, percent, barData, index) {
                  final isToday = index == spots.length - 1;
                  return FlDotCirclePainter(
                    radius: isToday ? 4.5 : 3,
                    color: isToday
                        ? AppColors.stitchPrimary
                        : AppColors.stitchAccent,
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
                    AppColors.stitchAccent.withValues(alpha: 0.28),
                    AppColors.stitchPrimary.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoadingCard() {
    return Container(
      height: 220,
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.stitchBorder),
      ),
      child: Center(
        child: Text(
          'Memuat grafik penjualan...',
          style: GoogleFonts.inter(
            fontSize: 12,
            color: AppColors.stitchTextMuted,
          ),
        ),
      ),
    );
  }

  Widget _buildErrorCard() {
    return Container(
      height: 220,
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.stitchBorder),
      ),
      child: Center(
        child: Text(
          'Gagal memuat grafik penjualan',
          style: GoogleFonts.inter(
            fontSize: 12,
            color: AppColors.stitchTextMuted,
          ),
        ),
      ),
    );
  }
}
