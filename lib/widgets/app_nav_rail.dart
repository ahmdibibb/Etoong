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

/// Rail navigasi vertikal yang selalu tampil di tablet.
///
/// Diambil alih dari drawer supaya kasir tidak perlu membuka panel yang
/// menutupi layar hanya untuk pindah halaman.
class AppNavRail extends ConsumerWidget {
  const AppNavRail({super.key, required this.currentRoute});

  final String currentRoute;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cartCount = ref.watch(cartProvider).length;
    final accessAsync = ref.watch(storeAccessProvider);
    final destinations = visibleDestinations(
      NavigationContext(
        access: accessAsync.hasError ? null : accessAsync.value,
        branches: ref.watch(branchesProvider).value,
        isRekapKasEnabled: FeatureFlags.isRekapKasEnabled,
        isAttendanceEnabled: FeatureFlags.isAbsensiEnabled,
        hasEmailMembers: ref.watch(hasEmailMembersProvider),
      ),
    );
    final activeUri = Uri.parse(currentRoute);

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
                  for (final item in destinations.where(
                    (item) =>
                        item.destination.action ==
                        AppDestinationAction.navigate,
                  ))
                    _RailItem(
                      destination: item.destination,
                      isLocked: item.isLocked,
                      isActive: item.destination.matches(activeUri),
                      badgeCount: item.destination.route == '/pos'
                          ? cartCount
                          : 0,
                      onTap: () => _onTap(context, item),
                    ),
                ],
              ),
            ),
            const Divider(height: 1, thickness: 1, color: AppColors.border),
            _RailProfile(ref: ref),
            _RailLogout(onTap: () => _confirmLogout(context, ref)),
          ],
        ),
      ),
    );
  }

  void _onTap(BuildContext context, VisibleAppDestination item) {
    final destination = item.destination;
    if (item.isLocked) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('${destination.label} sedang disiapkan'),
            behavior: SnackBarBehavior.floating,
            backgroundColor: AppColors.textPrimary,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppTheme.radiusSm),
            ),
          ),
        );
      return;
    }
    if (destination.matches(Uri.parse(currentRoute))) return;
    context.go(destination.route!);
  }

  Future<void> _confirmLogout(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Keluar Akun'),
        content: const Text('Apakah Anda yakin ingin keluar dari Etoong?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Ya, Keluar'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      ref.read(authNotifierProvider.notifier).signOut();
    }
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
    required this.isLocked,
    required this.isActive,
    required this.badgeCount,
    required this.onTap,
  });

  final AppDestination destination;
  final bool isLocked;
  final bool isActive;
  final int badgeCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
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

class _RailLogout extends StatelessWidget {
  const _RailLogout({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Keluar Akun',
      child: Semantics(
        button: true,
        label: 'Keluar Akun',
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.logout_rounded,
                      size: 20,
                      color: AppColors.error,
                    ),
                    const SizedBox(height: 2),
                    // maxLines + ellipsis: pada text scale 2.0 label tidak
                    // menambah tinggi rail di luar layar.
                    Text(
                      'Keluar Akun',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(
                        fontSize: 9,
                        fontWeight: FontWeight.w600,
                        color: AppColors.error,
                        height: 1.1,
                      ),
                    ),
                  ],
                ),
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
