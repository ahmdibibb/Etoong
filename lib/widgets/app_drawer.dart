import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../config/app_navigation.dart';
import '../config/app_theme.dart';
import '../config/feature_flags.dart';
import '../features/employees/providers/team_providers.dart';
import '../providers/auth_provider.dart';
import '../providers/branch_provider.dart';
import '../providers/cart_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/rbac_provider.dart';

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
    final branchesAsync = ref.watch(branchesProvider);
    final activeBranchName = branchesAsync.maybeWhen(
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
    final accessAsync = ref.watch(storeAccessProvider);
    final destinations = visibleDestinations(
      NavigationContext(
        access: accessAsync.hasError ? null : accessAsync.value,
        branches: branchesAsync.value,
        isRekapKasEnabled: FeatureFlags.isRekapKasEnabled,
        isAttendanceEnabled: FeatureFlags.isAbsensiEnabled,
        hasEmailMembers: ref.watch(hasEmailMembersProvider),
      ),
    );
    final activeUri = Uri.parse(activeRoute);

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
                  for (final group in [
                    AppDestinationGroup.main,
                    AppDestinationGroup.management,
                    AppDestinationGroup.quick,
                  ]) ...[
                    if (destinations.any(
                      (item) => item.destination.group == group,
                    ))
                      _buildSectionHeader(
                        group == AppDestinationGroup.quick
                            ? 'AKSES CEPAT'
                            : group == AppDestinationGroup.management
                            ? 'PENGELOLAAN'
                            : 'MENU UTAMA',
                      ),
                    for (final item in destinations.where(
                      (item) => item.destination.group == group,
                    ))
                      _buildMenuItem(
                        context: context,
                        icon: item.destination.icon,
                        activeIcon: item.destination.activeIcon,
                        title: item.destination.label,
                        route: item.destination.route!,
                        isActive: item.destination.matches(activeUri),
                        isPush: item.destination.isPush,
                        isLocked: item.isLocked,
                        badgeText:
                            item.destination.route == '/pos' && cartCount > 0
                            ? '$cartCount'
                            : null,
                      ),
                  ],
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
        20,
        MediaQuery.of(context).padding.top + 16,
        8,
        14,
      ),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () => _navigate(context, '/settings'),
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: profileAsync.when(
                      data: (profile) {
                        final name = profile?.fullName?.trim() ?? '';
                        return _buildProfile(
                          name.isNotEmpty ? name : 'Kasir',
                          storeName,
                        );
                      },
                      loading: () => _buildProfile('Memuat...', storeName),
                      error: (_, _) => _buildProfile('Kasir', storeName),
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Tutup menu',
                icon: const Icon(
                  Icons.close_rounded,
                  color: AppColors.textSecondary,
                ),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(
                Icons.store_mall_directory_outlined,
                size: 18,
                color: AppColors.textSecondary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Cabang aktif',
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    Text(
                      activeBranchName.isEmpty
                          ? 'Belum dipilih'
                          : activeBranchName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildProfile(String displayName, String storeName) {
    final initial = displayName.isNotEmpty ? displayName[0].toUpperCase() : 'K';
    return Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: const BoxDecoration(
            color: AppColors.goldBase,
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Text(
            initial,
            style: GoogleFonts.inter(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              Text(
                storeName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  fontSize: 12.5,
                  color: AppColors.textSecondary,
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
    return Semantics(
      selected: isActive,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 2, horizontal: 10),
        decoration: BoxDecoration(
          color: isActive
              ? AppColors.goldBase.withValues(alpha: 0.08)
              : Colors.transparent,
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
                            style: GoogleFonts.inter(
                              fontWeight: FontWeight.w500,
                            ),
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
              padding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10.5,
              ),
              child: Row(
                children: [
                  Icon(
                    isActive ? activeIcon : icon,
                    size: 20,
                    color: isLocked
                        ? const Color(0xFF94A3B8)
                        : (isActive
                              ? AppColors.goldBase
                              : const Color(0xFF475569)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      title,
                      style: GoogleFonts.inter(
                        fontSize: 13.5,
                        fontWeight: isActive
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: isLocked
                            ? const Color(0xFF94A3B8)
                            : (isActive
                                  ? AppColors.goldBase
                                  : const Color(0xFF1E293B)),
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
                        color: const Color(0xFFDC2626),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        badgeText,
                        style: GoogleFonts.inter(
                          color: Colors.white,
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
                    // Expanded + ellipsis: pada text scale 2.0 label tidak
                    // memotong drawer, dan tetap terbaca utuh bila muat.
                    Flexible(
                      child: Text(
                        'Keluar Akun',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFFE11D48),
                        ),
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
