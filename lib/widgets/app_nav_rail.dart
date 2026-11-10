import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../config/app_theme.dart';
import '../config/feature_flags.dart';
import '../providers/auth_provider.dart';
import '../providers/cart_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/rbac_provider.dart';
import '../config/permissions.dart';

/// Satu destinasi pada rail navigasi tablet.
class NavRailDestination {
  const NavRailDestination({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.route,
    this.matchPrefix,
    this.isLocked = false,
    this.permission,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final String route;

  /// Awalan path yang dianggap milik destinasi ini. Default: [route].
  final String? matchPrefix;

  /// Destinasi yang fiturnya sedang dikunci tetap tampil, tapi ditandai gembok.
  final bool isLocked;

  /// Izin server yang diperlukan agar destinasi tampil (null = semua peran).
  final String? permission;

  bool matches(String location) =>
      location.startsWith(matchPrefix ?? route) ||
      (route == '/dashboard' && location == '/');
}

/// Rail navigasi vertikal yang selalu tampil di tablet.
///
/// Diambil alih dari drawer supaya kasir tidak perlu membuka panel yang
/// menutupi layar hanya untuk pindah halaman.
class AppNavRail extends ConsumerWidget {
  const AppNavRail({super.key, required this.currentRoute});

  final String currentRoute;

  static final List<NavRailDestination> _destinations = [
    const NavRailDestination(
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
      label: 'Beranda',
      route: '/dashboard',
    ),
    const NavRailDestination(
      icon: Icons.point_of_sale_outlined,
      activeIcon: Icons.point_of_sale_rounded,
      label: 'Kasir',
      route: '/pos',
    ),
    const NavRailDestination(
      icon: Icons.inventory_2_outlined,
      activeIcon: Icons.inventory_2_rounded,
      label: 'Produk',
      route: '/products',
    ),
    const NavRailDestination(
      icon: Icons.local_shipping_outlined,
      activeIcon: Icons.local_shipping_rounded,
      label: 'Pembelian',
      route: '/purchasing',
      permission: Perm.purchasingManage,
    ),
    const NavRailDestination(
      icon: Icons.fact_check_outlined,
      activeIcon: Icons.fact_check_rounded,
      label: 'Opname',
      route: '/stock-opname',
      permission: Perm.opnameCount,
    ),
    const NavRailDestination(
      icon: Icons.swap_vert_circle_outlined,
      activeIcon: Icons.swap_vert_circle_rounded,
      label: 'Mutasi',
      route: '/inventory',
      permission: Perm.inventoryView,
    ),
    const NavRailDestination(
      icon: Icons.lock_clock_outlined,
      activeIcon: Icons.lock_clock_rounded,
      label: 'Shift',
      route: '/cash-shift',
      permission: Perm.shiftOpen,
    ),
    const NavRailDestination(
      icon: Icons.account_balance_wallet_outlined,
      activeIcon: Icons.account_balance_wallet_rounded,
      label: 'Rekap Kas',
      route: '/rekap-kas',
      isLocked: !FeatureFlags.isRekapKasEnabled,
    ),
    const NavRailDestination(
      icon: Icons.badge_outlined,
      activeIcon: Icons.badge_rounded,
      label: 'Absensi',
      route: '/absensi',
      isLocked: !FeatureFlags.isAbsensiEnabled,
    ),
    const NavRailDestination(
      icon: Icons.analytics_outlined,
      activeIcon: Icons.analytics_rounded,
      label: 'Laporan',
      route: '/reports',
    ),
    const NavRailDestination(
      icon: Icons.settings_outlined,
      activeIcon: Icons.settings_rounded,
      label: 'Pengaturan',
      route: '/settings',
    ),
    const NavRailDestination(
      icon: Icons.store_mall_directory_outlined,
      activeIcon: Icons.store_mall_directory_rounded,
      label: 'Cabang',
      route: '/branches',
    ),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cartCount = ref.watch(cartProvider).length;

    return Container(
      width: AppTheme.kNavRailWidth,
      color: Colors.white,
      child: SafeArea(
        right: false,
        child: Column(
          children: [
            const _RailBrand(),
            const SizedBox(height: 8),
            const Divider(height: 1, thickness: 1, color: AppColors.border),
            const SizedBox(height: 8),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                children: [
                  for (final d in _destinations.where(
                    (d) =>
                        d.permission == null || canWidget(ref, d.permission!),
                  ))
                    _RailItem(
                      destination: d,
                      isActive: d.matches(currentRoute),
                      badgeCount: d.route == '/pos' ? cartCount : 0,
                      onTap: () => _onTap(context, d),
                    ),
                ],
              ),
            ),
            const Divider(height: 1, thickness: 1, color: AppColors.border),
            _RailProfile(ref: ref),
          ],
        ),
      ),
    );
  }

  void _onTap(BuildContext context, NavRailDestination d) {
    if (d.isLocked) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('${d.label} sedang disiapkan'),
            behavior: SnackBarBehavior.floating,
            backgroundColor: AppColors.textPrimary,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppTheme.radiusSm),
            ),
          ),
        );
      return;
    }
    if (d.matches(currentRoute)) return;
    context.go(d.route);
  }
}

class _RailBrand extends StatelessWidget {
  const _RailBrand();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 10),
      child: Column(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.goldBase,
              borderRadius: BorderRadius.circular(AppTheme.radiusMd),
            ),
            alignment: Alignment.center,
            child: const Icon(
              Icons.storefront_rounded,
              color: Colors.white,
              size: 21,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Etoong',
            style: GoogleFonts.inter(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }
}

class _RailItem extends StatelessWidget {
  const _RailItem({
    required this.destination,
    required this.isActive,
    required this.badgeCount,
    required this.onTap,
  });

  final NavRailDestination destination;
  final bool isActive;
  final int badgeCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isLocked = destination.isLocked;
    final iconColor = isLocked
        ? AppColors.textMuted
        : (isActive ? Colors.white : AppColors.textSecondary);
    final labelColor = isLocked
        ? AppColors.textMuted
        : (isActive ? Colors.white : AppColors.textPrimary);

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Semantics(
        selected: isActive,
        button: true,
        label: destination.label,
        child: Material(
          color: isActive ? AppColors.goldBase : Colors.transparent,
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              height: 62,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Icon(
                        isActive ? destination.activeIcon : destination.icon,
                        size: 22,
                        color: iconColor,
                      ),
                      if (badgeCount > 0)
                        Positioned(
                          top: -5,
                          right: -9,
                          child: Container(
                            constraints: const BoxConstraints(minWidth: 16),
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            height: 16,
                            decoration: BoxDecoration(
                              color: AppColors.error,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: Colors.white,
                                width: 1.5,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              '$badgeCount',
                              style: GoogleFonts.inter(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                                height: 1.1,
                              ),
                            ),
                          ),
                        ),
                      if (isLocked)
                        const Positioned(
                          right: -7,
                          top: -3,
                          child: Icon(
                            Icons.lock_rounded,
                            size: 10,
                            color: AppColors.textMuted,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      destination.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(
                        fontSize: 10.5,
                        fontWeight: isActive
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: labelColor,
                        height: 1.1,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Avatar kasir yang sedang login, sekaligus jalan cepat ke Pengaturan.
class _RailProfile extends StatelessWidget {
  const _RailProfile({required this.ref});

  final WidgetRef ref;

  @override
  Widget build(BuildContext context) {
    final profileAsync = ref.watch(profileProvider);
    final storeName = ref.watch(settingsProvider.select((s) => s.storeName));
    final name = profileAsync.maybeWhen(
      data: (profile) => profile?.fullName.trim() ?? '',
      orElse: () => '',
    );
    final initial = name.isNotEmpty ? name[0].toUpperCase() : 'K';
    final storeLabel = storeName.isNotEmpty ? storeName : 'Toko';

    return Tooltip(
      message: '${name.isEmpty ? 'Kasir' : name} · $storeLabel',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => context.go('/settings'),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: AppColors.goldBase.withValues(alpha: 0.08),
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.border),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    initial,
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.goldBase,
                    ),
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  name.isEmpty ? 'Kasir' : name.split(' ').first,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
