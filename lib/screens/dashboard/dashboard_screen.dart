import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../config/app_theme.dart';
import '../../providers/auth_provider.dart';
import '../../providers/product_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/transaction_provider.dart';
import '../../utils/date_range.dart';
import '../../utils/responsive.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/hamburger_button.dart';
import 'widgets/recent_transactions_section.dart';
import 'widgets/revenue_chart_section.dart';
import 'widgets/stats_section.dart';
import 'widgets/stitch_low_stock_card.dart';
import 'widgets/stitch_metrics_row.dart';
import 'widgets/stitch_payment_methods_card.dart';
import 'widgets/stitch_recent_transactions_card.dart';
import 'widgets/stitch_tablet_header.dart';
import 'widgets/stitch_weekly_chart_card.dart';
import 'widgets/stitch_welcome_banner.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  String _getGreeting() {
    final hour = DateRange.nowJakarta().hour;
    if (hour < 11) return 'Selamat Pagi';
    if (hour < 15) return 'Selamat Siang';
    if (hour < 18) return 'Selamat Sore';
    return 'Selamat Malam';
  }

  String _getInitials(String name) {
    if (name.trim().isEmpty) return 'K';
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length == 1) {
      return parts[0].substring(0, parts[0].length >= 2 ? 2 : 1).toUpperCase();
    }
    return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
  }

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(todayStatsProvider);
    ref.invalidate(recentTransactionsProvider);
    ref.invalidate(dailySalesProvider);
    ref.invalidate(profileProvider);
    ref.invalidate(productCountProvider);
    ref.invalidate(settingsProvider);
    ref.invalidate(productsProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (context.isTablet) {
      return _buildTabletScreen(context, ref);
    }
    return _buildMobileScreen(context, ref);
  }

  // ═════════════════════════════════════════════════════════════════════════════
  // TABLET SCREEN (Stitch POS Dashboard Design)
  // ═════════════════════════════════════════════════════════════════════════════
  Widget _buildTabletScreen(BuildContext context, WidgetRef ref) {
    return Scaffold(
      backgroundColor: const Color(0xFFF6FAFF),
      body: SafeArea(
        child: Column(
          children: [
            // ─── 1. Top Fixed Header Bar (Search, Statuses, Notifications, Profile) ───
            const StitchTabletHeader(),
            const Divider(height: 1, thickness: 1, color: AppColors.stitchBorder),

            // ─── 2. Scrollable Body Content ───
            Expanded(
              child: RefreshIndicator(
                color: AppColors.stitchPrimary,
                backgroundColor: Colors.white,
                onRefresh: () async => _refresh(ref),
                child: const SingleChildScrollView(
                  physics: AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // A. Welcome Greeting & Action CTAs
                      StitchWelcomeBanner(),
                      SizedBox(height: 20),

                      // B. 4 Key Stat Metric Cards Row
                      StitchMetricsRow(),
                      SizedBox(height: 24),

                      // C. Two-Column Split Layout
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Left Column (flex 7): Weekly Sales Chart & Payment Methods
                          Expanded(
                            flex: 7,
                            child: Column(
                              children: [
                                StitchWeeklyChartCard(),
                                SizedBox(height: 20),
                                StitchPaymentMethodsCard(),
                              ],
                            ),
                          ),
                          SizedBox(width: 20),

                          // Right Column (flex 5): Recent Transactions & Low Stock Alerts
                          Expanded(
                            flex: 5,
                            child: Column(
                              children: [
                                StitchRecentTransactionsCard(),
                                SizedBox(height: 20),
                                StitchLowStockCard(),
                              ],
                            ),
                          ),
                        ],
                      ),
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

  // ═════════════════════════════════════════════════════════════════════════════
  // MOBILE SCREEN (Original Unchanged Phone UI)
  // ═════════════════════════════════════════════════════════════════════════════
  Widget _buildMobileScreen(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(profileProvider);
    final settings = ref.watch(settingsProvider);

    final now = DateRange.nowJakarta();
    final formattedDate = DateFormat('EEEE, d MMMM yyyy', 'id_ID').format(now);
    final topPadding = MediaQuery.of(context).padding.top;
    final headerBannerHeight = topPadding + _headerContentHeight(context);

    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FB),
      drawer: const AppDrawer(),
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            // ─── Atmospheric Navy Banner (Scrolls with page & covers overscroll) ───
            Positioned(
              top: -400,
              left: 0,
              right: 0,
              height: 400 + headerBannerHeight,
              child: Container(color: const Color(0xFF0F172A)),
            ),

            // ─── Header navy ───
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 8),

                      // ─── Top App Bar on Dark Header ───
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              const AppHamburgerButton(
                                size: 38,
                                backgroundColor: Color(0x1FFFFFFF),
                                iconColor: Colors.white,
                              ),
                              const SizedBox(width: 12),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'ETOONG',
                                    style: GoogleFonts.inter(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                      letterSpacing: 0.8,
                                    ),
                                  ),
                                  Text(
                                    settings.storeName.isNotEmpty
                                        ? settings.storeName
                                        : 'Toko Utama',
                                    style: GoogleFonts.inter(
                                      fontSize: 11,
                                      color: const Color(0xFF94A3B8),
                                      fontWeight: FontWeight.w400,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),

                          // Avatar profil: jalan pintas ke drawer di ponsel.
                          InkWell(
                            onTap: () => openAppDrawer(context),
                            borderRadius: BorderRadius.circular(22),
                            child: Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.15),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.22),
                                ),
                              ),
                              alignment: Alignment.center,
                              child: profileAsync.when(
                                data: (profile) {
                                  final name = profile?.fullName.trim() ?? '';
                                  return Text(
                                    _getInitials(name),
                                    style: GoogleFonts.inter(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  );
                                },
                                loading: () => const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                ),
                                error: (_, _) => const Icon(
                                  Icons.person_outline_rounded,
                                  color: Colors.white,
                                  size: 18,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 18),

                      Text(
                        formattedDate,
                        style: GoogleFonts.inter(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w400,
                          color: const Color(0xFF94A3B8),
                        ),
                      ),
                      const SizedBox(height: 3),
                      profileAsync.when(
                        data: (profile) => Text(
                          '${_getGreeting()}, ${profile?.fullName ?? 'Kasir'}',
                          style: GoogleFonts.inter(
                            fontSize: 21,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                            letterSpacing: -0.4,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        loading: () => Text(
                          '${_getGreeting()}, Kasir',
                          style: GoogleFonts.inter(
                            fontSize: 21,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                        error: (_, _) => Text(
                          '${_getGreeting()}, Kasir',
                          style: GoogleFonts.inter(
                            fontSize: 21,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                  ),
                ),
              ),
            ),

            // ─── Body ponsel ───
            Positioned.fill(
              child: RefreshIndicator(
                color: Colors.white,
                backgroundColor: const Color(0xFF0F172A),
                onRefresh: () async => _refresh(ref),
                child: _buildMobileBody(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  double _headerContentHeight(BuildContext context) => 148.0;

  Widget _buildMobileBody(BuildContext context) {
    final topPadding = MediaQuery.of(context).padding.top;
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(height: topPadding + _headerContentHeight(context) + 8),

            // ─── Floating Hero Card (StatsSection overlapping header into body) ───
            const StatsSection(),

            const SizedBox(height: 20),

            // ─── Quick Actions Row ───
            _buildQuickActions(context),

            const SizedBox(height: 22),

            // ─── Tren Penjualan 7 Hari ───
            const RevenueChartSection(),

            const SizedBox(height: 22),

            // ─── Transaksi Terakhir ───
            const RecentTransactionsSection(),

            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickActions(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        _quickActionItem(
          context: context,
          icon: Icons.point_of_sale_rounded,
          label: 'Kasir POS',
          onTap: () => context.push('/pos'),
        ),
        _quickActionItem(
          context: context,
          icon: Icons.inventory_2_rounded,
          label: 'Katalog',
          onTap: () => context.push('/products'),
        ),
        _quickActionItem(
          context: context,
          icon: Icons.account_balance_wallet_rounded,
          label: 'Rekap Kas',
          onTap: () => context.push('/rekap-kas'),
        ),
        _quickActionItem(
          context: context,
          icon: Icons.receipt_long_rounded,
          label: 'Riwayat',
          onTap: () => context.push('/all-transactions'),
        ),
      ],
    );
  }

  Widget _quickActionItem({
    required BuildContext context,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFFE2E8F0), width: 1),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x06000000),
                    blurRadius: 8,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
              alignment: Alignment.center,
              child: Icon(icon, size: 22, color: const Color(0xFF0F172A)),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF334155),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
