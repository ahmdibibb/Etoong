import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../providers/transaction_provider.dart';
import '../../../utils/currency_formatter.dart';
import '../../../widgets/signed_sales_chart_scale.dart';

class RevenueChartSection extends ConsumerWidget {
  const RevenueChartSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dailySalesAsync = ref.watch(dailySalesProvider);

    return dailySalesAsync.when(
      data: (dailySales) => _buildCard(context, dailySales),
      loading: () => _buildLoadingCard(),
      error: (_, _) => _buildErrorCard(),
    );
  }

  Widget _buildCard(
    BuildContext context,
    List<Map<String, dynamic>> dailySales,
  ) {
    final total7Days = dailySales.fold<int>(
      0,
      (sum, e) => sum + ((e['total'] as num?)?.toInt() ?? 0),
    );

    final validDaysCount = dailySales.isEmpty ? 1 : dailySales.length;
    final avgDaily = total7Days ~/ validDaysCount;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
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
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Tren Penjualan Bersih 7 Hari',
                      style: GoogleFonts.inter(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Total: ${formatCurrency(total7Days)} tanpa pajak',
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w400,
                          color: const Color(0xFF64748B),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'Rata-rata',
                        style: GoogleFonts.inter(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF475569),
                        ),
                      ),
                    ),
                    const SizedBox(height: 3),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        '${formatCurrency(avgDaily)}/hari',
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF0F172A),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 18),

          // ─── Line Chart Visualization ───
          if (dailySales.isEmpty ||
              total7Days == 0 &&
                  dailySales.every((e) => (e['total'] ?? 0) == 0))
            Container(
              constraints: const BoxConstraints(minHeight: 140),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.show_chart_rounded,
                    size: 28,
                    color: Color(0xFFCBD5E1),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Belum ada transaksi dalam 7 hari terakhir',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      color: const Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
            )
          else
            _buildLineChart(context, dailySales),
        ],
      ),
    );
  }

  Widget _buildLineChart(
    BuildContext context,
    List<Map<String, dynamic>> dailySales,
  ) {
    final spots = <FlSpot>[];

    for (int i = 0; i < dailySales.length; i++) {
      final total = ((dailySales[i]['total'] as num?)?.toInt() ?? 0).toDouble();
      spots.add(FlSpot(i.toDouble(), total));
    }

    final scale = SignedSalesChartScale(spots.map((spot) => spot.y));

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
          minX: -0.5,
          maxX: spots.last.x + 0.5,
          minY: scale.minY,
          maxY: scale.maxY,
          extraLinesData: SignedSalesChartScale.zeroLine,
          clipData: const FlClipData.all(),
          gridData: const FlGridData(show: false),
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
                  final idx = value.toInt();
                  if (idx < 0 || idx >= dayLabels.length) {
                    return const SizedBox.shrink();
                  }
                  if (!showSalesDayLabel(
                    context,
                    meta,
                    idx,
                    dayLabels.length,
                  )) {
                    return const SizedBox.shrink();
                  }

                  final isToday = idx == dayLabels.length - 1;

                  return Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      dayLabels[idx],
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
                        color: isToday
                            ? const Color(0xFF0F172A)
                            : const Color(0xFF64748B),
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
              getTooltipColor: (_) => const Color(0xFF0F172A),
              tooltipBorder: BorderSide.none,
              tooltipPadding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 6,
              ),
              getTooltipItems: (touchedSpots) {
                return touchedSpots.map((spot) {
                  return LineTooltipItem(
                    formatCurrency(spot.y.toInt()),
                    GoogleFonts.inter(
                      color: Colors.white,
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
              color: const Color(0xFF0F172A),
              barWidth: 2.2,
              isStrokeCapRound: true,
              dotData: FlDotData(
                show: true,
                getDotPainter: (spot, percent, barData, index) {
                  final isToday = index == spots.length - 1;
                  return FlDotCirclePainter(
                    radius: isToday ? 4.5 : 3,
                    color: isToday
                        ? const Color(0xFF0F172A)
                        : const Color(0xFF475569),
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
                    const Color(0xFF0F172A).withValues(alpha: 0.08),
                    const Color(0xFF0F172A).withValues(alpha: 0.0),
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
      height: 200,
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Center(
        child: Text(
          'Memuat grafik penjualan...',
          style: GoogleFonts.inter(
            fontSize: 12,
            color: const Color(0xFF64748B),
          ),
        ),
      ),
    );
  }

  Widget _buildErrorCard() {
    return Container(
      height: 200,
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Center(
        child: Text(
          'Gagal memuat grafik penjualan',
          style: GoogleFonts.inter(
            fontSize: 12,
            color: const Color(0xFF64748B),
          ),
        ),
      ),
    );
  }
}
