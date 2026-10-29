import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(profileProvider);
    final settings = ref.watch(settingsProvider);

    final now = DateRange.nowJakarta();
    final formattedDate = DateFormat('EEEE, d MMMM yyyy', 'id_ID').format(now);

    final isTablet = context.isTablet;
    final topPadding = MediaQuery.of(context).padding.top;
    final headerBannerHeight = topPadding + _headerContentHeight(context);

    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FB),
      // Rail tablet menggantikan drawer, jadi drawer hanya dipasang di ponsel.
      drawer: isTablet ? null : const AppDrawer(),
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            // ─── 1. Atmospheric Navy Banner (Scrolls with page & covers overscroll) ───
            Positioned(
              top: -400,
              left: 0,
              right: 0,
              height: 400 + headerBannerHeight,
              child: Container(color: const Color(0xFF0F172A)),
            ),

            // ─── 2. Header navy, penuh lebar di ponsel maupun tablet ───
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
                              SizedBox(width: isTablet ? 0 : 12),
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
                              width: isTablet ? 44 : 38,
                              height: isTablet ? 44 : 38,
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
                                      fontSize: isTablet ? 15 : 13,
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
                            fontSize: isTablet ? 26 : 21,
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
                            fontSize: isTablet ? 26 : 21,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                        error: (_, _) => Text(
                          '${_getGreeting()}, Kasir',
                          style: GoogleFonts.inter(
                            fontSize: isTablet ? 26 : 21,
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

            // ─── 3. Body: satu kolom di ponsel, dua kolom di tablet ───
            Positioned.fill(
              child: RefreshIndicator(
                color: Colors.white,
                backgroundColor: const Color(0xFF0F172A),
                onRefresh: () async => _refresh(ref),
                child: isTablet
                    ? _buildTabletBody(context)
                    : _buildMobileBody(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Tinggi header navy di bawah status bar. Angka ini dipakai bersama oleh
  /// banner dan jarak awal body, supaya konten tidak pernah menabrak header.
  double _headerContentHeight(BuildContext context) =>
      context.isTablet ? 128.0 : 148.0;

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(todayStatsProvider);
    ref.invalidate(recentTransactionsProvider);
    ref.invalidate(dailySalesProvider);
    ref.invalidate(profileProvider);
    ref.invalidate(productCountProvider);
    ref.invalidate(settingsProvider);
  }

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

            // ─── Quick Actions Row (Inspired by reference shortcuts) ───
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

  /// Dua kolom yang scroll sendiri-sendiri: ringkasan kiri, tren & transaksi
  /// kanan. Keduanya mulai di bawah header navy sehingga tidak ada yang
  /// tertutup, dan di tablet landscape semuanya terbaca tanpa scroll panjang.
  Widget _buildTabletBody(BuildContext context) {
    final topPadding = MediaQuery.of(context).padding.top;
    final startGap = topPadding + _headerContentHeight(context) + 8;
    final sidePadding = context.isLargeTablet ? 28.0 : 20.0;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 5,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(sidePadding, startGap, 10, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const StatsSection(),
                const SizedBox(height: 20),
                _buildQuickActionsGrid(context),
              ],
            ),
          ),
        ),
        Expanded(
          flex: 6,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(10, startGap, sidePadding, 32),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RevenueChartSection(),
                SizedBox(height: 22),
                RecentTransactionsSection(),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Quick actions 2x2 di tablet. Dua kolom lebar, bukan satu baris empat ikon
  /// kecil: label dan keterangan tetap terbaca, dan sasaran sentuh jauh lebih
  /// besar untuk kasir yang bekerja sambil berdiri.
  Widget _buildQuickActionsGrid(BuildContext context) {
    final actions = <_QuickAction>[
      _QuickAction(
        icon: Icons.point_of_sale_rounded,
        label: 'Kasir POS',
        hint: 'Mulai transaksi baru',
        onTap: () => context.push('/pos'),
      ),
      _QuickAction(
        icon: Icons.inventory_2_rounded,
        label: 'Katalog',
        hint: 'Kelola produk & stok',
        onTap: () => context.push('/products'),
      ),
      _QuickAction(
        icon: Icons.account_balance_wallet_rounded,
        label: 'Rekap Kas',
        hint: 'Kas fisik & pengeluaran',
        onTap: () => context.push('/rekap-kas'),
      ),
      _QuickAction(
        icon: Icons.receipt_long_rounded,
        label: 'Riwayat',
        hint: 'Semua transaksi',
        onTap: () => context.push('/all-transactions'),
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 12.0;
        final tileWidth = (constraints.maxWidth - gap) / 2;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final action in actions)
              SizedBox(
                width: tileWidth,
                child: _QuickActionTile(action: action),
              ),
          ],
        );
      },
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

class _QuickAction {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.hint,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String hint;
  final VoidCallback onTap;
}

/// Tautan cepat bergaya kartu untuk tablet: ikon, judul, dan keterangan satu
/// baris yang menjelaskan ke mana tombol ini membawa kasir.
class _QuickActionTile extends StatelessWidget {
  const _QuickActionTile({required this.action});

  final _QuickAction action;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: action.onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 76),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: Icon(action.icon, size: 20, color: const Color(0xFF0F172A)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      action.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      action.hint,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w400,
                        color: const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
