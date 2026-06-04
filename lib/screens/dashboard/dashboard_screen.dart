import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../providers/auth_provider.dart';
import '../../providers/transaction_provider.dart';
import 'widgets/stats_section.dart';
import 'widgets/revenue_chart_section.dart';
import 'widgets/recent_transactions_section.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  // Custom Light Theme Colors based on user HTML mockup
  static const Color _bg = Color(0xFFF7F9FB);
  static const Color _posDark = Color(0xFF1A2B48);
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
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 24),
                child: StatsSection(),
              ),
            ),

            const SliverToBoxAdapter(child: SizedBox(height: 40)),

            // ─── TREN PENJUALAN ───
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 24),
                child: RevenueChartSection(),
              ),
            ),

            const SliverToBoxAdapter(child: SizedBox(height: 56)),

            // ─── TRANSAKSI TERBARU ───
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 24),
                child: RecentTransactionsSection(),
              ),
            ),
            
            const SliverToBoxAdapter(child: SizedBox(height: 40)),
          ],
        ),
      ),
    );
  }
}
