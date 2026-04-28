import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../config/app_theme.dart' show formatCurrency;
import '../../config/luxury_theme.dart';
import '../../providers/report_provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/report_pdf_service.dart';
import '../../widgets/chart_widgets.dart' show PaymentMethodPieChart;
import '../../widgets/custom_date_picker.dart';
import '../../widgets/transaction_detail_sheet.dart';
import '../../widgets/transaction_tile.dart';

class ReportScreen extends ConsumerStatefulWidget {
  const ReportScreen({super.key});

  @override
  ConsumerState<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends ConsumerState<ReportScreen> {
  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(reportFilterProvider);
    final reportAsync = ref.watch(reportDataProvider);

    return Scaffold(
      backgroundColor: LuxTheme.bg,
      body: SafeArea(
        child: RefreshIndicator(
          color: LuxTheme.goldBase,
          backgroundColor: LuxTheme.surface,
          onRefresh: () async {
            ref.invalidate(reportDataProvider);
          },
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ─── Header ───
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Laporan Analitik',
                        style: GoogleFonts.playfairDisplay(
                          fontSize: 24,
                          fontWeight: FontWeight.w600,
                          color: LuxTheme.goldBase,
                        ),
                      ),
                      GestureDetector(
                        onTap: () => _exportPdf(context, ref),
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: LuxTheme.surface,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: LuxTheme.border),
                          ),
                          child: const Icon(Icons.picture_as_pdf,
                              color: LuxTheme.goldBase, size: 20),
                        ),
                      ),
                    ],
                  ),
                ),
                
                const SizedBox(height: 24),

                // ─── Period Tabs ───
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: LuxTheme.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: LuxTheme.border),
                    ),
                    child: Row(
                      children: [
                        _periodTab('Hari', ReportPeriod.daily, filter.period),
                        _periodTab('Mgg', ReportPeriod.weekly, filter.period),
                        _periodTab('Bln', ReportPeriod.monthly, filter.period),
                        Expanded(
                          flex: 0,
                          child: GestureDetector(
                            onTap: () => _pickCustomDateRange(context),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              decoration: BoxDecoration(
                                color: filter.period == ReportPeriod.custom ? LuxTheme.goldBase.withValues(alpha: 0.15) : Colors.transparent,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                Icons.calendar_month_outlined,
                                size: 18,
                                color: filter.period == ReportPeriod.custom ? LuxTheme.goldBase : LuxTheme.textSecondary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // Period Subtitle
                Padding(
                  padding: const EdgeInsets.fromLTRB(28, 12, 24, 0),
                  child: Text(
                    _getPeriodSubtitle(filter),
                    style: const TextStyle(
                      fontSize: 12,
                      color: LuxTheme.textSecondary,
                      letterSpacing: 1,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),

                const SizedBox(height: 20),

                // ─── Stats & Content ───
                reportAsync.when(
                  data: (report) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Stat Cards - full width tanpa padding
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
                        color: LuxTheme.surface,
                        child: Column(
                            children: [
                              _luxuryStatRow(
                                label: 'Total Pendapatan',
                                value: formatCurrency(report.totalSales),
                                icon: Icons.account_balance_wallet_outlined,
                                trend: null, // Hard to calc without previous period, hide for now
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 16),
                                child: Divider(color: LuxTheme.border.withValues(alpha: 0.5), height: 1),
                              ),
                              _luxuryStatRow(
                                label: 'Total Transaksi',
                                value: '${report.totalTransactions}',
                                icon: Icons.receipt_long_outlined,
                                isSmall: true,
                              ),
                              const SizedBox(height: 12),
                              _luxuryStatRow(
                                label: 'Produk Terjual',
                                value: '${report.totalProductsSold}',
                                icon: Icons.inventory_2_outlined,
                                isSmall: true,
                              ),
                            ],
                          ),
                        ),

                      const SizedBox(height: 0),

                      // Chart - full width
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
                        color: LuxTheme.surface,
                        child: Column(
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
                              child: _buildLineChart(report, filter.period),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 8),

                      // Pie Chart - full width
                      Container(
                        width: double.infinity,
                        color: LuxTheme.surface,
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                        child: PaymentMethodPieChart(
                          cashPercentage: report.cashPercentage,
                          edcPercentage: report.edcPercentage,
                          transferPercentage: report.transferPercentage,
                          cashTotal: report.cashTotal,
                          edcTotal: report.edcTotal,
                          transferTotal: report.transferTotal,
                        ),
                      ),

                      const SizedBox(height: 8),

                      // Product Sales - full width
                      Container(
                        width: double.infinity,
                        color: LuxTheme.surface,
                        padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
                        child: _buildProductSalesSection(report),
                      ),

                      const SizedBox(height: 8),

                      // Transactions header
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Riwayat Transaksi',
                              style: GoogleFonts.playfairDisplay(
                                fontSize: 18,
                                fontWeight: FontWeight.w600,
                                color: LuxTheme.textPrimary,
                              ),
                            ),
                            if (report.transactions.length > 5)
                              GestureDetector(
                                onTap: () => context.push('/all-transactions'),
                                child: const Text(
                                  'Lihat Semua',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    color: LuxTheme.goldBase,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Transactions list - full width
                      report.transactions.isEmpty
                          ? Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(32),
                              color: LuxTheme.surface,
                              child: const Center(
                                child: Column(
                                  children: [
                                    Icon(Icons.receipt_long_outlined,
                                        size: 48, color: LuxTheme.textSecondary),
                                    SizedBox(height: 8),
                                    Text(
                                      'Tidak ada transaksi pada periode ini',
                                      style: TextStyle(color: LuxTheme.textSecondary),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : Container(
                              width: double.infinity,
                              color: LuxTheme.surface,
                              child: ListView.separated(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
                                itemCount: report.transactions.length > 5 ? 5 : report.transactions.length,
                                separatorBuilder: (_, __) => Divider(height: 1, color: LuxTheme.border.withValues(alpha: 0.5)),
                                itemBuilder: (context, index) {
                                  return Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 8),
                                    child: TransactionTile(
                                      transaction: report.transactions[index],
                                      onTap: () => TransactionDetailSheet.show(
                                        context,
                                        report.transactions[index],
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                      const SizedBox(height: 48),
                    ],
                  ),
                  loading: () => const Padding(
                    padding: EdgeInsets.all(40),
                    child: Center(child: CircularProgressIndicator(color: LuxTheme.goldBase)),
                  ),
                  error: (e, _) => Center(child: Text('Error: $e', style: const TextStyle(color: LuxTheme.textSecondary))),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _luxuryStatRow({
    required String label,
    required String value,
    required IconData icon,
    bool isSmall = false,
    String? trend,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: LuxTheme.textSecondary,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: GoogleFonts.inter(
                fontSize: isSmall ? 24 : 32,
                fontWeight: FontWeight.w700,
                color: LuxTheme.goldLight,
                letterSpacing: -0.5,
              ),
            ),
          ],
        ),
        if (trend != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: LuxTheme.successDim,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(Icons.arrow_upward, size: 12, color: LuxTheme.success),
                const SizedBox(width: 4),
                Text(
                  trend,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: LuxTheme.success,
                  ),
                ),
              ],
            ),
          )
        else
          Icon(icon, color: LuxTheme.goldBase.withValues(alpha: 0.5), size: isSmall ? 28 : 36),
      ],
    );
  }

  String _getPeriodSubtitle(ReportFilterState filter) {
    final df = DateFormat('dd MMM yyyy');
    switch (filter.period) {
      case ReportPeriod.daily:
        return 'HARI INI, ${df.format(filter.endDate).toUpperCase()}';
      case ReportPeriod.weekly:
        final start = filter.endDate.subtract(const Duration(days: 6));
        return '${df.format(start).toUpperCase()} - ${df.format(filter.endDate).toUpperCase()}';
      case ReportPeriod.monthly:
        return DateFormat('MMMM yyyy').format(filter.endDate).toUpperCase();
      case ReportPeriod.custom:
        return '${df.format(filter.startDate).toUpperCase()} - ${df.format(filter.endDate).toUpperCase()}';
    }
  }

  Widget _periodTab(String label, ReportPeriod period, ReportPeriod current) {
    final isSelected = period == current;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          if (period == ReportPeriod.monthly) {
            _pickMonth(context);
          } else {
            ref.read(reportFilterProvider.notifier).update(
                ref.read(reportFilterProvider).copyWith(period: period, endDate: DateTime.now()));
          }
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? LuxTheme.goldBase.withValues(alpha: 0.15) : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                color: isSelected ? LuxTheme.goldBase : LuxTheme.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }

  // Uses FL Chart for line/area chart instead of blocks
  Widget _buildLineChart(ReportData report, ReportPeriod period) {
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

  Widget _buildProductSalesSection(ReportData report) {
    final products = report.productSales;
    if (products.isEmpty) {
      return const SizedBox.shrink();
    }

    final displayCount = products.length > 5 ? 5 : products.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Produk Terjual',
              style: GoogleFonts.playfairDisplay(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: LuxTheme.textPrimary,
              ),
            ),
            if (products.length > 5)
              GestureDetector(
                onTap: () => _showAllProductSales(context, products),
                child: const Text(
                  'Lihat Semua',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: LuxTheme.goldBase,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          itemCount: displayCount,
          separatorBuilder: (_, __) => Divider(height: 1, color: LuxTheme.border.withValues(alpha: 0.5)),
          itemBuilder: (context, index) {
            final product = products[index];
            return _productSalesTile(product, index + 1);
          },
        ),
      ],
    );
  }

  Widget _productSalesTile(ProductSalesSummary product, int rank) {
    Color rankColor;
    if (rank == 1) {
      rankColor = LuxTheme.goldLight;
    } else if (rank == 2) {
      rankColor = LuxTheme.textSecondary;
    } else if (rank == 3) {
      rankColor = const Color(0xFFCD7F32);
    } else {
      rankColor = LuxTheme.border;
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          // Rank badge
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: rank <= 3 ? rankColor.withValues(alpha: 0.15) : LuxTheme.surfaceLight,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Center(
              child: Text(
                '$rank',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: rank <= 3 ? rankColor : LuxTheme.textSecondary,
                ),
              ),
            ),
          ),
          const SizedBox(width: 16),
          // Product name & revenue
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product.productName,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: LuxTheme.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  formatCurrency(product.totalRevenue),
                  style: const TextStyle(
                    fontSize: 12,
                    color: LuxTheme.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          // Quantity badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: LuxTheme.goldBase.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '${product.totalQuantity} pcs',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: LuxTheme.goldBase,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showAllProductSales(BuildContext context, List<ProductSalesSummary> products) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      isDismissible: true,
      enableDrag: true,
      useRootNavigator: true,
      barrierColor: Colors.black54,
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.85,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        builder: (_, scrollController) => Container(
          decoration: const BoxDecoration(
            color: LuxTheme.bgDark,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 8),
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: LuxTheme.borderLight,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Semua Produk (${products.length})',
                      style: GoogleFonts.playfairDisplay(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: LuxTheme.textPrimary,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: LuxTheme.textSecondary),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: LuxTheme.border),
              Expanded(
                child: ListView.separated(
                  controller: scrollController,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  itemCount: products.length,
                  separatorBuilder: (_, __) => Divider(height: 1, color: LuxTheme.border.withValues(alpha: 0.5)),
                  itemBuilder: (context, index) {
                    return _productSalesTile(products[index], index + 1);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickMonth(BuildContext context) async {
    final filter = ref.read(reportFilterProvider);
    final now = DateTime.now();

    final selectedMonth = await showDialog<DateTime>(
      context: context,
      builder: (ctx) {
        int selectedYear = filter.endDate.year;
        return StatefulBuilder(
          builder: (ctx, setDialogState) => AlertDialog(
            backgroundColor: LuxTheme.surface,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: LuxTheme.border)),
            title: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  icon: const Icon(Icons.chevron_left, color: LuxTheme.textPrimary),
                  onPressed: () {
                    setDialogState(() => selectedYear--);
                  },
                ),
                Text(
                  '$selectedYear',
                  style: GoogleFonts.playfairDisplay(fontSize: 18, fontWeight: FontWeight.w600, color: LuxTheme.textPrimary),
                ),
                IconButton(
                  icon: const Icon(Icons.chevron_right, color: LuxTheme.textPrimary),
                  onPressed: selectedYear < now.year
                      ? () {
                          setDialogState(() => selectedYear++);
                        }
                      : null,
                ),
              ],
            ),
            content: SizedBox(
              width: 300,
              height: 200,
              child: GridView.count(
                crossAxisCount: 3,
                childAspectRatio: 2,
                children: List.generate(12, (index) {
                  final month = index + 1;
                  final isDisabled = selectedYear == now.year && month > now.month;
                  final isCurrent = selectedYear == filter.endDate.year && month == filter.endDate.month && filter.period == ReportPeriod.monthly;
                  return GestureDetector(
                    onTap: isDisabled ? null : () {
                      Navigator.pop(ctx, DateTime(selectedYear, month, 15));
                    },
                    child: Container(
                      margin: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: isCurrent ? LuxTheme.goldBase.withValues(alpha: 0.2) : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isCurrent ? LuxTheme.goldBase : (isDisabled ? LuxTheme.borderLight : LuxTheme.border),
                        ),
                      ),
                      child: Center(
                        child: Text(
                          DateFormat('MMM').format(DateTime(2024, month)),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w500,
                            color: isDisabled ? LuxTheme.borderLight : (isCurrent ? LuxTheme.goldLight : LuxTheme.textPrimary),
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
          ),
        );
      },
    );

    if (selectedMonth != null) {
      ref.read(reportFilterProvider.notifier).update(
        filter.copyWith(
          period: ReportPeriod.monthly,
          endDate: selectedMonth,
        ),
      );
    }
  }

  Future<void> _pickCustomDateRange(BuildContext context) async {
    final filter = ref.read(reportFilterProvider);
    final picked = await showDialog<DateTimeRange>(
      context: context,
      builder: (context) {
        return ModernDateRangePicker(
          initialStartDate: filter.startDate,
          initialEndDate: filter.endDate,
        );
      },
    );

    if (picked != null) {
      ref.read(reportFilterProvider.notifier).update(filter.copyWith(
            period: ReportPeriod.custom,
            startDate: picked.start,
            endDate: picked.end,
          ));
    }
  }

  Future<void> _exportPdf(BuildContext context, WidgetRef ref) async {
    final reportAsync = ref.read(reportDataProvider);
    final settings = ref.read(settingsProvider);
    final filter = ref.read(reportFilterProvider);

    reportAsync.whenData((report) async {
      await ReportPdfService.exportPdf(
        report: report,
        settings: settings,
        filter: filter,
      );
    });
  }
}
