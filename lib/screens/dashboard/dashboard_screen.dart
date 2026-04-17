import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../config/app_theme.dart';
import '../../config/luxury_theme.dart';
import '../../providers/auth_provider.dart';
import '../../providers/product_provider.dart';
import '../../providers/transaction_provider.dart';
import '../../widgets/transaction_detail_sheet.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  String _getGreeting() {
    final hour = DateTime.now().hour;
    if (hour < 11) return 'Selamat Pagi';
    if (hour < 15) return 'Selamat Siang';
    if (hour < 18) return 'Selamat Sore';
    return 'Selamat Malam';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(profileProvider);
    final todayStatsAsync = ref.watch(todayStatsProvider);
    final recentTxAsync = ref.watch(recentTransactionsProvider);
    final dailySalesAsync = ref.watch(dailySalesProvider);
    final todayTotal = ref.watch(todayTotalSalesProvider);
    final productCountAsync = ref.watch(productCountProvider);

    return Scaffold(
      backgroundColor: LuxTheme.bg,
      body: RefreshIndicator(
        color: LuxTheme.goldBase,
        backgroundColor: LuxTheme.surface,
        onRefresh: () async {
          ref.invalidate(todayStatsProvider);
          ref.invalidate(recentTransactionsProvider);
          ref.invalidate(dailySalesProvider);
          ref.invalidate(profileProvider);
        },
        child: CustomScrollView(
          slivers: [
            // ─── Header ───
            SliverToBoxAdapter(
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: profileAsync.when(
                          data: (profile) => Text(
                            '${_getGreeting()},\n${profile?.fullName ?? 'Kasir'}.',
                            style: GoogleFonts.playfairDisplay(
                              fontSize: 24,
                              fontWeight: FontWeight.w500,
                              color: LuxTheme.textPrimary,
                              height: 1.3,
                            ),
                          ),
                          loading: () => Text(
                            '${_getGreeting()},\nKasir.',
                            style: GoogleFonts.playfairDisplay(
                              fontSize: 24,
                              fontWeight: FontWeight.w500,
                              color: LuxTheme.textPrimary,
                              height: 1.3,
                            ),
                          ),
                          error: (_, __) => Text(
                            '${_getGreeting()},\nKasir.',
                            style: GoogleFonts.playfairDisplay(
                              fontSize: 24,
                              fontWeight: FontWeight.w500,
                              color: LuxTheme.textPrimary,
                              height: 1.3,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: LuxTheme.goldBase.withValues(alpha: 0.3),
                            width: 1,
                          ),
                        ),
                        child: ClipOval(
                          child: Image.asset(
                            'assets/images/icon.png',
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            const SliverToBoxAdapter(child: SizedBox(height: 24)),

            // ─── Revenue Card ───
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: LuxTheme.goldBase.withValues(alpha: 0.4),
                    ),
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color(0xFFB89B72),
                        Color(0xFF755D3E),
                        Color(0xFF30281E),
                      ],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.5),
                        blurRadius: 25,
                        offset: const Offset(0, 10),
                      ),
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.3),
                        blurRadius: 10,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'PENDAPATAN HARI INI',
                          style: TextStyle(
                            fontSize: 11,
                            letterSpacing: 2,
                            fontWeight: FontWeight.w500,
                            color: LuxTheme.textSecondary.withValues(alpha: 0.8),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          formatCurrency(todayTotal),
                          style: GoogleFonts.playfairDisplay(
                            fontSize: 38,
                            fontWeight: FontWeight.w400,
                            color: LuxTheme.textPrimary,
                            letterSpacing: 1.5,
                          ),
                        ),
                        const SizedBox(height: 12),
                        todayStatsAsync.when(
                          data: (stats) {
                            final count = stats['count'] as int;
                            return Row(
                              children: [
                                Text(
                                  '$count transaksi',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    color: LuxTheme.goldLight,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'hari ini',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: LuxTheme.textSecondary.withValues(alpha: 0.7),
                                  ),
                                ),
                              ],
                            );
                          },
                          loading: () => const Text(
                            '...',
                            style: TextStyle(
                              fontSize: 13,
                              color: LuxTheme.goldLight,
                            ),
                          ),
                          error: (_, __) => const SizedBox.shrink(),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            const SliverToBoxAdapter(child: SizedBox(height: 20)),

            // ─── Metric Cards Row ───
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Row(
                  children: [
                    Expanded(
                      child: todayStatsAsync.when(
                        data: (stats) => _metricCard(
                          icon: Icons.shopping_bag_outlined,
                          label: 'TRANSAKSI HARI INI',
                          value: '${stats['count']}',
                        ),
                        loading: () => _metricCard(
                          icon: Icons.shopping_bag_outlined,
                          label: 'TRANSAKSI HARI INI',
                          value: '...',
                        ),
                        error: (_, __) => _metricCard(
                          icon: Icons.shopping_bag_outlined,
                          label: 'TRANSAKSI HARI INI',
                          value: '0',
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: productCountAsync.when(
                        data: (count) => _metricCard(
                          icon: Icons.inventory_2_outlined,
                          label: 'TOTAL PRODUK',
                          value: '$count',
                        ),
                        loading: () => _metricCard(
                          icon: Icons.inventory_2_outlined,
                          label: 'TOTAL PRODUK',
                          value: '...',
                        ),
                        error: (_, __) => _metricCard(
                          icon: Icons.inventory_2_outlined,
                          label: 'TOTAL PRODUK',
                          value: '0',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SliverToBoxAdapter(child: SizedBox(height: 20)),

            // ─── Sales Performance Chart ───
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: dailySalesAsync.when(
                  data: (dailySales) => _buildSalesChart(dailySales),
                  loading: () => _chartPlaceholder('Memuat grafik...'),
                  error: (e, _) => _chartPlaceholder('Gagal memuat grafik'),
                ),
              ),
            ),

            const SliverToBoxAdapter(child: SizedBox(height: 24)),

            // ─── Recent Transactions Header ───
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Transaksi Terbaru',
                      style: GoogleFonts.playfairDisplay(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: LuxTheme.textPrimary,
                      ),
                    ),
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
            ),

            const SliverToBoxAdapter(child: SizedBox(height: 12)),

            // ─── Recent Transactions List ───
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: recentTxAsync.when(
                  data: (transactions) {
                    if (transactions.isEmpty) {
                      return Container(
                        padding: const EdgeInsets.all(32),
                        decoration: BoxDecoration(
                          color: LuxTheme.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: LuxTheme.border),
                        ),
                        child: const Center(
                          child: Column(
                            children: [
                              Icon(Icons.receipt_long_outlined,
                                  size: 48, color: LuxTheme.textSecondary),
                              SizedBox(height: 8),
                              Text(
                                'Belum ada transaksi hari ini',
                                style: TextStyle(
                                  color: LuxTheme.textSecondary,
                                  fontSize: 14,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }

                    final recent = transactions.take(5).toList();
                    return Container(
                      decoration: BoxDecoration(
                        color: LuxTheme.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: LuxTheme.border),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.2),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        itemCount: recent.length,
                        separatorBuilder: (_, __) =>
                            Divider(height: 1, color: LuxTheme.border.withValues(alpha: 0.5)),
                        itemBuilder: (context, index) {
                          return _LuxTransactionTile(
                            transaction: recent[index],
                            onTap: () => TransactionDetailSheet.show(
                              context,
                              recent[index],
                            ),
                          );
                        },
                      ),
                    );
                  },
                  loading: () => Container(
                    padding: const EdgeInsets.all(32),
                    decoration: BoxDecoration(
                      color: LuxTheme.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: LuxTheme.border),
                    ),
                    child: const Center(
                      child: Text('Memuat transaksi...',
                          style: TextStyle(color: LuxTheme.textSecondary)),
                    ),
                  ),
                  error: (e, _) => Center(
                      child: Text('Error: $e',
                          style: const TextStyle(color: LuxTheme.textSecondary))),
                ),
              ),
            ),

            const SliverToBoxAdapter(child: SizedBox(height: 100)),
          ],
        ),
      ),
    );
  }

  // ─── Metric Card ───
  Widget _metricCard({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: LuxTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: LuxTheme.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.2),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: LuxTheme.goldBase, size: 24),
          const SizedBox(height: 16),
          Text(
            label,
            style: const TextStyle(
              fontSize: 10,
              letterSpacing: 1.2,
              fontWeight: FontWeight.w500,
              color: LuxTheme.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: GoogleFonts.playfairDisplay(
              fontSize: 28,
              fontWeight: FontWeight.w400,
              color: LuxTheme.textPrimary,
              letterSpacing: 1,
            ),
          ),
        ],
      ),
    );
  }

  // ─── Sales Chart ───
  Widget _buildSalesChart(List<Map<String, dynamic>> dailySales) {
    final spots = <FlSpot>[];
    double maxVal = 0;

    for (int i = 0; i < dailySales.length; i++) {
      final total = (dailySales[i]['total'] as int).toDouble();
      spots.add(FlSpot(i.toDouble(), total));
      if (total > maxVal) maxVal = total;
    }

    final maxY = maxVal == 0 ? 100000.0 : maxVal * 1.3;

    // Day labels
    final dayLabels = dailySales.map((e) {
      final date = DateTime.parse(e['date'] as String);
      const days = ['Min', 'Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab'];
      return days[date.weekday % 7];
    }).toList();

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: LuxTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: LuxTheme.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.3),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Tren Penjualan',
                style: GoogleFonts.playfairDisplay(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: LuxTheme.textPrimary,
                ),
              ),
              const Text(
                '7 hari terakhir',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: LuxTheme.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          SizedBox(
            height: 180,
            child: LineChart(
              LineChartData(
                minY: 0,
                maxY: maxY,
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: maxY / 4,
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
                      getTitlesWidget: (value, meta) {
                        final idx = value.toInt();
                        if (idx < 0 || idx >= dayLabels.length) {
                          return const SizedBox.shrink();
                        }
                        return Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Text(
                            dayLabels[idx],
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w500,
                              color: LuxTheme.textSecondary,
                              letterSpacing: 0.5,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                lineTouchData: LineTouchData(
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipColor: (_) => LuxTheme.bg,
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
                    curveSmoothness: 0.35,
                    color: LuxTheme.goldBase,
                    barWidth: 2,
                    isStrokeCapRound: true,
                    dotData: FlDotData(
                      show: true,
                      getDotPainter: (spot, percent, barData, index) {
                        if (index == spots.length - 1) {
                          return FlDotCirclePainter(
                            radius: 4,
                            color: LuxTheme.goldLight,
                            strokeWidth: 2,
                            strokeColor: LuxTheme.surface,
                          );
                        }
                        return FlDotCirclePainter(
                          radius: 2.5,
                          color: LuxTheme.goldLight,
                          strokeWidth: 0,
                          strokeColor: Colors.transparent,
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
            ),
          ),
        ],
      ),
    );
  }

  Widget _chartPlaceholder(String message) {
    return Container(
      height: 260,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: LuxTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: LuxTheme.border),
      ),
      child: Center(
        child: Text(message,
            style: const TextStyle(color: LuxTheme.textSecondary)),
      ),
    );
  }
}

// ─── Luxury Transaction Tile (dark theme variant) ───
class _LuxTransactionTile extends StatelessWidget {
  final dynamic transaction;
  final VoidCallback? onTap;

  const _LuxTransactionTile({required this.transaction, this.onTap});

  @override
  Widget build(BuildContext context) {
    final isCash = transaction.paymentMethod == 'Cash' ||
        transaction.paymentMethod == 'Tunai';
    final methodLabel = isCash ? 'Cash' : 'EDC';

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
        child: Row(
          children: [
            // Icon
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: isCash
                    ? const Color(0xFF22C55E).withValues(alpha: 0.1)
                    : const Color(0xFF3B82F6).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                isCash ? Icons.payments_outlined : Icons.credit_card,
                size: 20,
                color: isCash
                    ? const Color(0xFF22C55E)
                    : const Color(0xFF3B82F6),
              ),
            ),
            const SizedBox(width: 12),
            // Details
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    transaction.invoiceNumber,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: LuxTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _formatTime(transaction.createdAt),
                    style: const TextStyle(
                      fontSize: 12,
                      color: LuxTheme.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            // Amount + badge
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  formatCurrency(transaction.totalAmount),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: LuxTheme.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: isCash
                        ? const Color(0xFF22C55E).withValues(alpha: 0.1)
                        : const Color(0xFF3B82F6).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    methodLabel,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: isCash
                          ? const Color(0xFF22C55E)
                          : const Color(0xFF3B82F6),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _formatTime(DateTime dateTime) {
    final local = dateTime.toLocal();
    final h = local.hour.toString().padLeft(2, '0');
    final m = local.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }
}
