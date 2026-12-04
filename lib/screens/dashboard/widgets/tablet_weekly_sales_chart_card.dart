import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../config/app_theme.dart';
import '../../../providers/transaction_provider.dart';
import '../../../utils/currency_formatter.dart';
import '../../../widgets/signed_sales_chart_scale.dart';

/// Kartu grafik tren penjualan 7 hari terakhir pada dashboard tablet.
///
/// Sumber data: `dailySalesProvider` (7 hari, urut naik, hari terakhir = hari
/// ini). Batang hari ini ditonjolkan; sisanya memakai warna redup. Angka yang
/// ditampilkan identik dengan kartu `RevenueChartSection` versi ponsel karena
/// keduanya membaca provider yang sama.
class TabletWeeklySalesChartCard extends ConsumerWidget {
  const TabletWeeklySalesChartCard({super.key, this.stretch = false});

  final bool stretch;

  static const List<String> _dayNames = [
    'Sen',
    'Sel',
    'Rab',
    'Kam',
    'Jum',
    'Sab',
    'Min',
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dailySalesAsync = ref.watch(dailySalesProvider);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x06000000),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: dailySalesAsync.when(
        data: (rows) => _buildContent(context, rows),
        loading: () => const SizedBox(
          height: 260,
          child: Center(
            child: CircularProgressIndicator(
              color: AppColors.accent,
              strokeWidth: 2,
            ),
          ),
        ),
        error: (_, _) => SizedBox(
          height: 260,
          child: Center(
            child: Text(
              'Gagal memuat grafik penjualan',
              style: GoogleFonts.inter(color: AppColors.inkMuted),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContent(
    BuildContext context,
    List<Map<String, dynamic>> dailySales,
  ) {
    final totals = dailySales
        .map((e) => (e['total'] as num?)?.toInt() ?? 0)
        .toList(growable: false);
    final weekTotal = totals.fold<int>(0, (sum, value) => sum + value);
    final hasData = totals.any((total) => total != 0);
    final daysCount = totals.isEmpty ? 1 : totals.length;
    final average = weekTotal ~/ daysCount;

    var bestIndex = 0;
    for (var i = 1; i < totals.length; i++) {
      if (totals[i] > totals[bestIndex]) bestIndex = i;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ─── Header: Judul & Total Minggu ───
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Tren Penjualan Bersih Mingguan',
                    style: GoogleFonts.inter(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Penjualan bersih 7 hari terakhir, tanpa pajak',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      fontWeight: FontWeight.w400,
                      color: AppColors.inkMuted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppColors.accentSurface,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  formatCurrency(weekTotal),
                  style: GoogleFonts.inter(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.accent,
                  ),
                ),
              ),
            ),
          ],
        ),

        const SizedBox(height: 20),

        if (!hasData)
          _buildEmptyState()
        else if (stretch)
          Expanded(child: _buildBarChart(context, totals, dailySales))
        else
          _buildBarChart(context, totals, dailySales),

        const SizedBox(height: 16),

        // ─── Footer: Rata-rata & Hari Terbaik ───
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: _buildFooterMetric(
                label: 'Rata-rata / hari',
                value: formatCurrency(average),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildFooterMetric(
                label: 'Hari terbaik',
                value: !hasData
                    ? '-'
                    : '${_labelFor(dailySales[bestIndex])} · '
                          '${formatCurrency(totals[bestIndex])}',
                alignEnd: true,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildFooterMetric({
    required String label,
    required String value,
    bool alignEnd = false,
  }) {
    return Column(
      crossAxisAlignment: alignEnd
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.inter(
            fontSize: 11.5,
            fontWeight: FontWeight.w400,
            color: AppColors.inkMuted,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: GoogleFonts.inter(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: AppColors.ink,
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyState() {
    return Container(
      height: 180,
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.show_chart_rounded,
            size: 28,
            color: AppColors.accentMuted,
          ),
          const SizedBox(height: 8),
          Text(
            'Belum ada transaksi dalam 7 hari terakhir',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(fontSize: 12, color: AppColors.inkMuted),
          ),
        ],
      ),
    );
  }

  Widget _buildBarChart(
    BuildContext context,
    List<int> totals,
    List<Map<String, dynamic>> dailySales,
  ) {
    final scale = SignedSalesChartScale(totals);
    final todayIndex = totals.length - 1;

    return SizedBox(
      height: 180,
      width: double.infinity,
      child: BarChart(
        BarChartData(
          minY: scale.minY,
          maxY: scale.maxY,
          extraLinesData: SignedSalesChartScale.zeroLine,
          alignment: BarChartAlignment.spaceAround,
          gridData: const FlGridData(show: false),
          borderData: FlBorderData(show: false),
          barTouchData: BarTouchData(
            touchTooltipData: BarTouchTooltipData(
              fitInsideHorizontally: true,
              fitInsideVertically: true,
              getTooltipColor: (_) => AppColors.ink,
              tooltipBorder: BorderSide.none,
              tooltipPadding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 6,
              ),
              getTooltipItem: (group, groupIndex, rod, rodIndex) {
                return BarTooltipItem(
                  formatCurrency(rod.toY.round()),
                  GoogleFonts.inter(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                );
              },
            ),
          ),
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
                reservedSize: 28,
                getTitlesWidget: (value, meta) {
                  final index = value.toInt();
                  if (index < 0 || index >= dailySales.length) {
                    return const SizedBox.shrink();
                  }
                  if (!showSalesDayLabel(context, meta, index, totals.length)) {
                    return const SizedBox.shrink();
                  }
                  final isToday = index == todayIndex;
                  return Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _labelFor(dailySales[index]),
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
                        color: isToday ? AppColors.ink : AppColors.inkMuted,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          barGroups: [
            for (var i = 0; i < totals.length; i++)
              BarChartGroupData(
                x: i,
                barRods: [
                  BarChartRodData(
                    toY: totals[i].toDouble(),
                    width: 18,
                    color: totals[i] < 0
                        ? AppColors.onErrorSurface
                        : i == todayIndex
                        ? AppColors.accent
                        : AppColors.primarySoft,
                    borderRadius: totals[i] < 0
                        ? const BorderRadius.vertical(
                            bottom: Radius.circular(6),
                          )
                        : const BorderRadius.vertical(top: Radius.circular(6)),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  /// Label hari singkat dari entri `{'date': 'yyyy-MM-dd', 'total': int}`.
  String _labelFor(Map<String, dynamic> entry) {
    final raw = entry['date'];
    if (raw is! String) return '';
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return '';
    return _dayNames[parsed.weekday - 1];
  }
}
