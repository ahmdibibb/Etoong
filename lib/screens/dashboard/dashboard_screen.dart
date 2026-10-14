import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../widgets/hamburger_button.dart';
import '../../widgets/app_drawer.dart';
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
      drawer: const AppDrawer(),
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
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // ─── Top Bar: Hamburger Menu & Date Badge ───
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const AppHamburgerButton(),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: const Color(0xFFE5E7EB)),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x08000000),
                                  blurRadius: 8,
                                  offset: Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.calendar_today_rounded,
                                  size: 13,
                                  color: _gray500,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  DateFormat('dd MMM yyyy').format(DateTime.now()),
                                  style: GoogleFonts.playfairDisplay(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: _posDark,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),

                      // ─── Greeting Title ───
                      profileAsync.when(
                        data: (profile) => Text(
                          '${_getGreeting()},\n${profile?.fullName ?? 'Kasir'}.',
                          style: GoogleFonts.playfairDisplay(
                            fontSize: 34,
                            fontWeight: FontWeight.w700,
                            height: 1.15,
                            color: _posDark,
                          ),
                        ),
                        loading: () => Text(
                          '${_getGreeting()},\nKasir.',
                          style: GoogleFonts.playfairDisplay(
                            fontSize: 34,
                            fontWeight: FontWeight.w700,
                            height: 1.15,
                            color: _posDark,
                          ),
                        ),
                        error: (_, _) => Text(
                          '${_getGreeting()},\nKasir.',
                          style: GoogleFonts.playfairDisplay(
                            fontSize: 34,
                            fontWeight: FontWeight.w700,
                            height: 1.15,
                            color: _posDark,
                          ),
                        ),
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
