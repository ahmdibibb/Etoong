import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../config/luxury_theme.dart';
import '../../../providers/transaction_provider.dart';
import '../../../utils/currency_formatter.dart';

class RevenueChartSection extends ConsumerWidget {
  const RevenueChartSection({super.key});

  static const Color _posDark = Color(0xFF1A2B48);
  static const Color _cardBorder = Color(0xFFF3F4F6); // gray-100
  static const Color _gray500 = Color(0xFF6B7280);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dailySalesAsync = ref.watch(dailySalesProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Tren Penjualan',
          style: GoogleFonts.playfairDisplay(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: _posDark,
          ),
        ),
        const SizedBox(height: 24),
        dailySalesAsync.when(
          data: (dailySales) => _buildSalesChart(dailySales),
          loading: () => _chartPlaceholder('Memuat grafik...'),
          error: (e, _) => _chartPlaceholder('Gagal memuat grafik'),
        ),
      ],
    );
  }

  Widget _buildSalesChart(List<Map<String, dynamic>> dailySales) {
    if (dailySales.isEmpty) {
      return _chartPlaceholder('Belum ada data...');
    }

    final spots = <FlSpot>[];
    double maxVal = 0;

    for (int i = 0; i < dailySales.length; i++) {
      final total = (dailySales[i]['total'] as int).toDouble();
      spots.add(FlSpot(i.toDouble(), total));
      if (total > maxVal) maxVal = total;
    }

    final maxY = maxVal == 0 ? 100000.0 : maxVal * 1.3;

    final dayLabels = dailySales.map((e) {
      final date = DateTime.parse(e['date'] as String);
      const days = ['Min', 'Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab'];
      return days[date.weekday % 7];
    }).toList();

    return SizedBox(
      height: 180,
      width: double.infinity,
      child: LineChart(
        LineChartData(
          minY: 0,
          maxY: maxY,
          clipData: const FlClipData.none(),
          gridData: const FlGridData(show: false),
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
                  if (idx < 0 || idx >= dayLabels.length) {
                    return const SizedBox.shrink();
                  }
                  return Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      dayLabels[idx],
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: _gray500,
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
              tooltipBorder: const BorderSide(color: _cardBorder),
              getTooltipItems: (touchedSpots) {
                return touchedSpots.map((spot) {
                  return LineTooltipItem(
                    formatCurrency(spot.y.toInt()),
                    const TextStyle(
                      color: _posDark,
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
              color: _posDark,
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
                    _posDark.withValues(alpha: 0.3),
                    _posDark.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chartPlaceholder(String message) {
    return Container(
      height: 180,
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _cardBorder),
      ),
      child: Center(
        child: Text(message, style: const TextStyle(color: _gray500)),
      ),
    );
  }
}
