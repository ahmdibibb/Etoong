import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../config/app_theme.dart';
import '../../widgets/hamburger_button.dart';
import '../../widgets/app_drawer.dart';
import '../../providers/auth_provider.dart';
import '../../providers/product_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/transaction_provider.dart';
import 'widgets/stats_section.dart';
import 'widgets/revenue_chart_section.dart';
import 'widgets/recent_transactions_section.dart';
import '../../utils/date_range.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  String _getGreeting() {
    final hour = DateRange.nowJakarta().hour;
    if (hour < 11) return 'Selamat Pagi';
    if (hour < 15) return 'Selamat Siang';
    if (hour < 18) return 'Selamat Sore';
    return 'Selamat Malam';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(profileProvider);

    final now = DateRange.nowJakarta();
    final formattedDate = DateFormat('EEEE, d MMMM yyyy', 'id_ID').format(now);

    return Scaffold(
      backgroundColor: AppColors.stitchBg,
      drawer: const AppDrawer(),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            // ─── 1. Fixed Stitch-Style Top Bar ───
            Container(
              padding: EdgeInsets.only(
                top: MediaQuery.of(context).padding.top + 8,
                left: 16,
                right: 16,
                bottom: 12,
              ),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(
                  bottom: BorderSide(color: AppColors.stitchBorder, width: 1),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Color(0x06000000),
                    blurRadius: 8,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Left: Hamburger + App Icon + Screen Title
                  Row(
                    children: [
                      IconButton(
                        icon: const Icon(
                          Icons.menu_rounded,
                          color: AppColors.stitchTextDark,
                          size: 24,
                        ),
                        onPressed: () => openAppDrawer(context),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 36,
                          minHeight: 36,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: AppColors.stitchAccent,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        alignment: Alignment.center,
                        child: const Icon(
                          Icons.point_of_sale_rounded,
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'Beranda',
                        style: GoogleFonts.inter(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: AppColors.stitchTextDark,
                          letterSpacing: -0.2,
                        ),
                      ),
                    ],
                  ),

                  // Right: Profile Avatar Button
                  InkWell(
                    onTap: () => openAppDrawer(context),
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: const BoxDecoration(
                        color: AppColors.stitchPrimary,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: profileAsync.when(
                        data: (profile) {
                          final name = profile?.fullName.trim();
                          if (name != null && name.isNotEmpty) {
                            return Text(
                              name[0].toUpperCase(),
                              style: GoogleFonts.inter(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            );
                          }
                          return const Icon(
                            Icons.person_rounded,
                            color: Colors.white,
                            size: 18,
                          );
                        },
                        loading: () => const Icon(
                          Icons.person_rounded,
                          color: Colors.white,
                          size: 18,
                        ),
                        error: (_, _) => const Icon(
                          Icons.person_rounded,
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // ─── 2. Scrollable Body ───
            Expanded(
              child: RefreshIndicator(
                color: AppColors.stitchPrimary,
                backgroundColor: Colors.white,
                onRefresh: () async {
                  ref.invalidate(todayStatsProvider);
                  ref.invalidate(recentTransactionsProvider);
                  ref.invalidate(dailySalesProvider);
                  ref.invalidate(profileProvider);
                  ref.invalidate(productCountProvider);
                  ref.invalidate(settingsProvider);
                },
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // ─── Dynamic Greeting Section ───
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            formattedDate,
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              fontWeight: FontWeight.w400,
                              color: AppColors.stitchTextMuted,
                            ),
                          ),
                          const SizedBox(height: 2),
                          profileAsync.when(
                            data: (profile) => Text(
                              '${_getGreeting()}, ${profile?.fullName ?? 'Kasir'}',
                              style: GoogleFonts.inter(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: AppColors.stitchTextDark,
                                letterSpacing: -0.2,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            loading: () => Text(
                              '${_getGreeting()}, Kasir',
                              style: GoogleFonts.inter(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: AppColors.stitchTextDark,
                              ),
                            ),
                            error: (_, _) => Text(
                              '${_getGreeting()}, Kasir',
                              style: GoogleFonts.inter(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: AppColors.stitchTextDark,
                              ),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 16),

                      // ─── 3 Stat Cards (Penjualan, Transaksi, Katalog) ───
                      const StatsSection(),

                      const SizedBox(height: 16),

                      // ─── Tren Penjualan (Enclosed Card with Line Chart) ───
                      const RevenueChartSection(),

                      const SizedBox(height: 20),

                      // ─── Transaksi Terbaru (Card List) ───
                      const RecentTransactionsSection(),

                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
