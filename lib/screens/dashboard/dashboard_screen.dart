import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../config/app_theme.dart' show formatCurrency;
import '../../config/luxury_theme.dart';
import '../../providers/auth_provider.dart';
import '../../providers/product_provider.dart';
import '../../providers/transaction_provider.dart';
import '../../widgets/transaction_detail_sheet.dart';
import '../../widgets/transaction_tile.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  // Custom Light Theme Colors based on user HTML mockup
  static const Color _bg = Color(0xFFF7F9FB);
  static const Color _posDark = Color(0xFF1A2B48);
  static const Color _cardBorder = Color(0xFFF3F4F6); // gray-100
  static const Color _gray400 = Color(0xFF9CA3AF);
  static const Color _gray500 = Color(0xFF6B7280);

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
      backgroundColor: _bg,
      body: RefreshIndicator(
        color: _posDark,
        backgroundColor: Colors.white,
        onRefresh: () async {
          ref.invalidate(todayStatsProvider);
          ref.invalidate(recentTransactionsProvider);
          ref.invalidate(dailySalesProvider);
          ref.invalidate(profileProvider);
        },
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverSafeArea(
              bottom: false,
              sliver: SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: profileAsync.when(
                          data: (profile) => Text(
                            '${_getGreeting()},\n${profile?.fullName ?? 'Kasir'}.',
                            style: GoogleFonts.playfairDisplay(
                              fontSize: 36,
                              fontWeight: FontWeight.w700,
                              height: 1.1,
                              color: _posDark,
                            ),
                          ),
                          loading: () => Text(
                            '${_getGreeting()},\nKasir.',
                            style: GoogleFonts.playfairDisplay(
                              fontSize: 36,
                              fontWeight: FontWeight.w700,
                              height: 1.1,
                              color: _posDark,
                            ),
                          ),
                          error: (_, __) => Text(
                            '${_getGreeting()},\nKasir.',
                            style: GoogleFonts.playfairDisplay(
                              fontSize: 36,
                              fontWeight: FontWeight.w700,
                              height: 1.1,
                              color: _posDark,
                            ),
                          ),
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            DateFormat('dd MMM').format(DateTime.now()),
                            style: GoogleFonts.playfairDisplay(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              color: _posDark,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            DateFormat('yyyy').format(DateTime.now()),
                            style: const TextStyle(
                              fontSize: 13,
                              color: _gray500,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // ─── TOP STATISTICS ───
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  children: [
                    // Main Income Card
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: _cardBorder),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x0A000000), // 4% black shadow
                            blurRadius: 30,
                            offset: Offset(0, 8),
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'PENDAPATAN HARI INI',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.5,
                              color: _gray500,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            formatCurrency(todayTotal),
                            style: GoogleFonts.inter(
                              fontSize: 36,
                              fontWeight: FontWeight.w700,
                              color: _posDark,
                              letterSpacing: -0.5,
                            ),
                          ),
                          const SizedBox(height: 8),
                          dailySalesAsync.when(
                            data: (sales) {
                              if (sales.length < 2) return const SizedBox.shrink();
                              final today = (sales.last['total'] as int).toDouble();
                              final yesterday = (sales[sales.length - 2]['total'] as int).toDouble();
                              
                              if (yesterday == 0 && today > 0) {
                                return const Text(
                                  '+100.0% dari kemarin',
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: Colors.green,
                                    fontWeight: FontWeight.w600,
                                  ),
                                );
                              } else if (yesterday == 0) {
                                return const Text(
                                  '0.0% dari kemarin',
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: _gray400,
                                    fontWeight: FontWeight.w500,
                                  ),
                                );
                              }
                              
                              final diff = today - yesterday;
                              final percent = (diff / yesterday * 100).abs().toStringAsFixed(1);
                              final isUp = diff >= 0;
                              
                              return Text(
                                '${isUp ? '+' : '-'}$percent% dari kemarin',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: isUp ? Colors.green : Colors.red,
                                  fontWeight: FontWeight.w600,
                                ),
                              );
                            },
                            loading: () => const Text('...', style: TextStyle(fontSize: 14, color: _gray400)),
                            error: (_, __) => const SizedBox.shrink(),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    
                    // Secondary Stats Grid
                    Row(
                      children: [
                        Expanded(
                          child: todayStatsAsync.when(
                            data: (stats) => _smallStatCard(
                              icon: Icons.shopping_bag_outlined,
                              label: 'TRANSAKSI HARI INI',
                              value: '${stats['count']}',
                            ),
                            loading: () => _smallStatCard(
                              icon: Icons.shopping_bag_outlined,
                              label: 'TRANSAKSI\nHARI INI',
                              value: '...',
                            ),
                            error: (_, __) => _smallStatCard(
                              icon: Icons.shopping_bag_outlined,
                              label: 'TRANSAKSI\nHARI INI',
                              value: '0',
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: productCountAsync.when(
                            data: (count) => _smallStatCard(
                              icon: Icons.inventory_2_outlined,
                              label: 'TOTAL PRODUK',
                              value: '$count',
                            ),
                            loading: () => _smallStatCard(
                              icon: Icons.inventory_2_outlined,
                              label: 'TOTAL PRODUK',
                              value: '...',
                            ),
                            error: (_, __) => _smallStatCard(
                              icon: Icons.inventory_2_outlined,
                              label: 'TOTAL PRODUK',
                              value: '0',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            const SliverToBoxAdapter(child: SizedBox(height: 40)),

            // ─── TREN PENJUALAN ───
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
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
                ),
              ),
            ),

            const SliverToBoxAdapter(child: SizedBox(height: 56)),

            // ─── TRANSAKSI TERBARU ───
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Transaksi Terbaru',
                          style: GoogleFonts.playfairDisplay(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: _posDark,
                          ),
                        ),
                        InkWell(
                          onTap: () => context.push('/all-transactions'),
                          child: const Text(
                            'Lihat Semua',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: _gray500,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    recentTxAsync.when(
                      data: (transactions) {
                        if (transactions.isEmpty) {
                          return const Padding(
                            padding: EdgeInsets.symmetric(vertical: 32),
                            child: Center(
                              child: Text(
                                'Belum ada transaksi',
                                style: TextStyle(color: _gray400),
                              ),
                            ),
                          );
                        }

                        final recent = transactions.take(3).toList();
                        return Column(
                          children: recent.map((tx) {
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: _cardBorder),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: Color(0x05000000),
                                      blurRadius: 10,
                                      offset: Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: TransactionTile(
                                  transaction: tx,
                                  onTap: () => TransactionDetailSheet.show(context, tx),
                                ),
                              ),
                            );
                          }).toList(),
                        );
                      },
                      loading: () => const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(child: CircularProgressIndicator(color: _posDark)),
                      ),
                      error: (e, _) => Center(child: Text('Error: $e', style: const TextStyle(color: _gray500))),
                    ),
                  ],
                ),
              ),
            ),
            
            const SliverToBoxAdapter(child: SizedBox(height: 40)),
          ],
        ),
      ),
    );
  }

  // ─── Component Helpers ───

  Widget _smallStatCard({required IconData icon, required String label, required String value}) {
    // Normalizing label to handle text overflow
    String normalizedLabel = label.replaceAll('\n', ' ');
    if (normalizedLabel.length > 20) {
      normalizedLabel = normalizedLabel.substring(0, 17) + '...';
    }
    
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _cardBorder),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A000000), // 4% black shadow
            blurRadius: 30,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: _posDark,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: Colors.white, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded( // Added expanded to prevent layout overflow errors
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  normalizedLabel,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: _gray500,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: GoogleFonts.inter(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    color: _posDark,
                    height: 1,
                    letterSpacing: -0.3,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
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
