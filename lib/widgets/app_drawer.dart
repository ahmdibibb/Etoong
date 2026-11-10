import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../config/feature_flags.dart';
import '../providers/auth_provider.dart';
import '../providers/branch_provider.dart';
import '../providers/cart_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/rbac_provider.dart';
import '../config/permissions.dart';

class AppDrawer extends ConsumerWidget {
  final String? currentRoute;

  const AppDrawer({super.key, this.currentRoute});

  void _navigate(
    BuildContext context,
    String targetRoute, {
    bool isPush = false,
  }) {
    // Tutup drawer terlebih dahulu
    final navigator = Navigator.of(context, rootNavigator: true);
    if (navigator.canPop()) {
      navigator.pop();
    }

    // Navigasi ke rute tujuan
    Future.microtask(() {
      if (!context.mounted) return;
      if (isPush) {
        context.push(targetRoute);
      } else {
        context.go(targetRoute);
      }
    });
  }

  void _confirmLogout(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: const BoxDecoration(
                color: Color(0xFFFEE2E2),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.logout_rounded,
                color: Color(0xFFDC2626),
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Text(
              'Keluar Akun',
              style: GoogleFonts.inter(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF0F172A),
              ),
            ),
          ],
        ),
        content: Text(
          'Apakah Anda yakin ingin keluar dari aplikasi Etoong?',
          style: GoogleFonts.inter(
            fontSize: 13.5,
            color: const Color(0xFF475569),
            height: 1.4,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(
              'Batal',
              style: GoogleFonts.inter(
                color: const Color(0xFF64748B),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              final navigator = Navigator.of(context, rootNavigator: true);
              if (navigator.canPop()) {
                navigator.pop();
              }
              ref.read(authNotifierProvider.notifier).signOut();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: Text(
              'Ya, Keluar',
              style: GoogleFonts.inter(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(profileProvider);
    final settings = ref.watch(settingsProvider);
    final cartCount = ref.watch(cartProvider).length;
    final activeBranchName = ref.watch(branchesProvider).maybeWhen(
      data: (branches) {
        for (final branch in branches) {
          if (branch.isCurrent) return branch.name;
        }
        return settings.storeName;
      },
      orElse: () => settings.storeName,
    );

    // Deteksi route aktif saat ini
    String activeRoute = currentRoute ?? '';
    if (activeRoute.isEmpty) {
      try {
        activeRoute = GoRouterState.of(context).uri.toString();
      } catch (_) {
        try {
          activeRoute = GoRouter.of(
            context,
          ).routerDelegate.currentConfiguration.uri.toString();
        } catch (_) {
          activeRoute = '/dashboard';
        }
      }
    }

    return Drawer(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.only(
          topRight: Radius.circular(20),
          bottomRight: Radius.circular(20),
        ),
      ),
      child: SafeArea(
        top: false,
        bottom: true,
        child: Column(
          children: [
            // ─── Header Drawer ───
            _buildDrawerHeader(
              context,
              profileAsync,
              settings,
              activeBranchName,
            ),

            // ─── Navigation List ───
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 8),
                children: [
                  _buildSectionHeader('MENU UTAMA'),
                  _buildMenuItem(
                    context: context,
                    icon: Icons.dashboard_outlined,
                    activeIcon: Icons.dashboard_rounded,
                    title: 'Beranda',
                    route: '/dashboard',
                    isActive: activeRoute == '/dashboard' || activeRoute == '/',
                  ),
                  _buildMenuItem(
                    context: context,
                    icon: Icons.point_of_sale_outlined,
                    activeIcon: Icons.point_of_sale_rounded,
                    title: 'Kasir (POS)',
                    route: '/pos',
                    isActive: activeRoute.startsWith('/pos'),
                    badgeText: cartCount > 0 ? '$cartCount' : null,
                  ),
                  _buildMenuItem(
                    context: context,
                    icon: Icons.inventory_2_outlined,
                    activeIcon: Icons.inventory_2_rounded,
                    title: 'Katalog Produk',
                    route: '/products',
                    isActive: activeRoute.startsWith('/products'),
                  ),
                  _buildMenuItem(
                    context: context,
                    icon: Icons.fact_check_outlined,
                    activeIcon: Icons.fact_check_rounded,
                    title: 'Stok Opname',
                    route: '/stock-opname',
                    isActive: activeRoute.startsWith('/stock-opname'),
                  ),
                  if (canWidget(ref, Perm.purchasingManage))
                    _buildMenuItem(
                      context: context,
                      icon: Icons.local_shipping_outlined,
                      activeIcon: Icons.local_shipping_rounded,
                      title: 'Pembelian',
                      route: '/purchasing',
                      isActive: activeRoute.startsWith('/purchasing'),
                    ),
                  if (canWidget(ref, Perm.inventoryView))
                    _buildMenuItem(
                      context: context,
                      icon: Icons.swap_vert_circle_outlined,
                      activeIcon: Icons.swap_vert_circle_rounded,
                      title: 'Mutasi Stok',
                      route: '/inventory',
                      isActive: activeRoute.startsWith('/inventory'),
                    ),
                  if (canWidget(ref, Perm.shiftOpen))
                    _buildMenuItem(
                      context: context,
                      icon: Icons.lock_clock_outlined,
                      activeIcon: Icons.lock_clock_rounded,
                      title: 'Shift Kasir',
                      route: '/cash-shift',
                      isActive: activeRoute.startsWith('/cash-shift'),
                    ),
                  _buildMenuItem(
                    context: context,
                    icon: Icons.account_balance_wallet_outlined,
                    activeIcon: Icons.account_balance_wallet_rounded,
                    title: 'Rekap Kas',
                    route: '/rekap-kas',
                    isActive: activeRoute.startsWith('/rekap-kas'),
                    isLocked: !FeatureFlags.isRekapKasEnabled,
                  ),
                  _buildMenuItem(
                    context: context,
                    icon: Icons.badge_outlined,
                    activeIcon: Icons.badge_rounded,
                    title: 'Absensi',
                    route: '/absensi',
                    isActive: activeRoute.startsWith('/absensi'),
                    isLocked: !FeatureFlags.isAbsensiEnabled,
                  ),
                  _buildMenuItem(
                    context: context,
                    icon: Icons.insights_outlined,
                    activeIcon: Icons.insights_rounded,
                    title: 'Laporan',
                    route: '/reports',
                    isActive: activeRoute.startsWith('/reports'),
                  ),
                  _buildMenuItem(
                    context: context,
                    icon: Icons.settings_outlined,
                    activeIcon: Icons.settings_suggest_rounded,
                    title: 'Pengaturan Toko',
                    route: '/settings',
                    isActive: activeRoute.startsWith('/settings'),
                  ),
                  _buildMenuItem(
                    context: context,
                    icon: Icons.store_mall_directory_outlined,
                    activeIcon: Icons.store_mall_directory_rounded,
                    title: 'Kelola Cabang',
                    route: '/branches',
                    isActive: activeRoute.startsWith('/branches'),
                  ),
                  if (canWidget(ref, Perm.staffManage))
                    _buildMenuItem(
                      context: context,
                      icon: Icons.shield_outlined,
                      activeIcon: Icons.shield_rounded,
                      title: 'Kelola Akses',
                      route: '/access',
                      isActive: activeRoute.startsWith('/access'),
                    ),

                  const SizedBox(height: 12),
                  _buildSectionHeader('AKSES CEPAT'),
                  _buildMenuItem(
                    context: context,
                    icon: Icons.receipt_long_outlined,
                    activeIcon: Icons.receipt_long_rounded,
                    title: 'Riwayat Transaksi',
                    route: '/all-transactions',
                    isActive: activeRoute == '/all-transactions',
                    isPush: true,
                  ),
                ],
              ),
            ),

            // ─── Footer Section ───
            _buildDrawerFooter(context, ref),
          ],
        ),
      ),
    );
  }

  Widget _buildDrawerHeader(
    BuildContext context,
    AsyncValue<dynamic> profileAsync,
    SettingsState settings,
    String activeBranchName,
  ) {
    final storeName = settings.storeName.isNotEmpty
        ? settings.storeName
        : 'Toko Utama';

    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
        18,
        MediaQuery.of(context).padding.top + 16,
        14,
        16,
      ),
      decoration: const BoxDecoration(color: Color(0xFF0F172A)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Baris Atas: Brand & Tombol Close
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.18),
                          width: 1,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.storefront_rounded,
                        color: Colors.white,
                        size: 19,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'ETOONG',
                            style: GoogleFonts.inter(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              letterSpacing: 0.6,
                            ),
                          ),
                          Text(
                            'Point of Sale & Kasir',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                              fontSize: 11,
                              color: const Color(0xFF94A3B8),
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(
                  Icons.close_rounded,
                  color: Color(0xFF94A3B8),
                  size: 20,
                ),
                onPressed: () => Navigator.of(context).pop(),
                visualDensity: VisualDensity.compact,
                splashRadius: 18,
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Profil Card (Ketuk untuk ke Pengaturan)
          InkWell(
            onTap: () => _navigate(context, '/settings'),
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.12),
                  width: 1,
                ),
              ),
              child: profileAsync.when(
                data: (profile) {
                  final name = profile?.fullName?.trim() ?? '';
                  final initial = name.isNotEmpty ? name[0].toUpperCase() : 'K';
                  return _buildProfileCardContent(
                    name.isNotEmpty ? name : 'Kasir',
                    initial,
                    storeName,
                  );
                },
                loading: () =>
                    _buildProfileCardContent('Memuat...', 'K', storeName),
                error: (_, _) =>
                    _buildProfileCardContent('Kasir', 'K', storeName),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.store_mall_directory_outlined,
                  size: 18,
                  color: Color(0xFFCBD5E1),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Cabang aktif',
                        style: GoogleFonts.inter(
                          fontSize: 10.5,
                          color: const Color(0xFF94A3B8),
                        ),
                      ),
                      Text(
                        activeBranchName.isEmpty
                            ? 'Belum dipilih'
                            : activeBranchName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProfileCardContent(
    String displayName,
    String initial,
    String storeName,
  ) {
    return Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.15),
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Text(
            initial,
            style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                displayName,
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 1),
              Text(
                storeName,
                style: GoogleFonts.inter(
                  fontSize: 11,
                  color: const Color(0xFF94A3B8),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          decoration: BoxDecoration(
            color: const Color(0xFF14532D).withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: const Color(0xFF22C55E).withValues(alpha: 0.4),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 5,
                height: 5,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0xFF4ADE80),
                ),
              ),
              const SizedBox(width: 4),
              Text(
                'Aktif',
                style: GoogleFonts.inter(
                  color: const Color(0xFF4ADE80),
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
      child: Text(
        title,
        style: GoogleFonts.inter(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: const Color(0xFF64748B),
          letterSpacing: 0.8,
        ),
      ),
    );
  }

  Widget _buildMenuItem({
    required BuildContext context,
    required IconData icon,
    required IconData activeIcon,
    required String title,
    required String route,
    required bool isActive,
    bool isPush = false,
    bool isLocked = false,
    String? badgeText,
  }) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 2, horizontal: 10),
      decoration: BoxDecoration(
        color: isActive ? const Color(0xFF0F172A) : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            if (isLocked) {
              final navigator = Navigator.of(context, rootNavigator: true);
              if (navigator.canPop()) {
                navigator.pop();
              }
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Row(
                    children: [
                      const Icon(
                        Icons.lock_outline_rounded,
                        color: Colors.white,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Fitur $title sedang dalam pemeliharaan (Segera hadir)',
                          style: GoogleFonts.inter(fontWeight: FontWeight.w500),
                        ),
                      ),
                    ],
                  ),
                  backgroundColor: const Color(0xFF0F172A),
                  behavior: SnackBarBehavior.floating,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              );
              return;
            }
            _navigate(context, route, isPush: isPush);
          },
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10.5),
            child: Row(
              children: [
                Icon(
                  isActive ? activeIcon : icon,
                  size: 20,
                  color: isLocked
                      ? const Color(0xFF94A3B8)
                      : (isActive ? Colors.white : const Color(0xFF475569)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: GoogleFonts.inter(
                      fontSize: 13.5,
                      fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                      color: isLocked
                          ? const Color(0xFF94A3B8)
                          : (isActive ? Colors.white : const Color(0xFF1E293B)),
                    ),
                  ),
                ),
                if (isLocked)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.lock_rounded,
                          size: 10,
                          color: Color(0xFF64748B),
                        ),
                        const SizedBox(width: 3),
                        Text(
                          'Terkunci',
                          style: GoogleFonts.inter(
                            color: const Color(0xFF64748B),
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  )
                else if (badgeText != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2.5,
                    ),
                    decoration: BoxDecoration(
                      color: isActive ? Colors.white : const Color(0xFFDC2626),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      badgeText,
                      style: GoogleFonts.inter(
                        color: isActive
                            ? const Color(0xFF0F172A)
                            : Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDrawerFooter(BuildContext context, WidgetRef ref) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFE2E8F0), width: 1)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Tombol Keluar Akun
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => _confirmLogout(context, ref),
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10.5,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF1F2),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFFECDD3), width: 1),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.logout_rounded,
                      color: Color(0xFFE11D48),
                      size: 18,
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'Keluar Akun',
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFFE11D48),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          const SizedBox(height: 10),

          // Versi Aplikasi
          Text(
            'Etoong POS v1.0.0',
            style: GoogleFonts.inter(
              fontSize: 11,
              fontWeight: FontWeight.w400,
              color: const Color(0xFF94A3B8),
            ),
          ),
        ],
      ),
    );
  }
}
