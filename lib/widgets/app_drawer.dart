import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../config/app_navigation.dart';
import '../config/app_theme.dart';
import '../config/feature_flags.dart';
import '../config/permissions.dart';
import '../features/cash_shift/providers/cash_register_status_provider.dart';
import '../features/cash_shift/widgets/cash_register_actions.dart';
import '../features/devices/providers/device_providers.dart';
import '../features/employees/providers/team_providers.dart';
import '../features/lock/providers/lock_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/branch_provider.dart';
import '../providers/cart_provider.dart';
import '../providers/connectivity_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/rbac_provider.dart';
import '../providers/workspace_provider.dart';
import '../screens/pos/widgets/open_cash_register_popup.dart';

class AppDrawer extends ConsumerWidget {
  final String? currentRoute;

  const AppDrawer({super.key, this.currentRoute});

  static String resolveActiveRoute(BuildContext context, String? currentRoute) {
    final route = currentRoute ?? '';
    if (route.isNotEmpty) return route;
    try {
      return GoRouterState.of(context).uri.toString();
    } catch (_) {
      try {
        return GoRouter.of(
          context,
        ).routerDelegate.currentConfiguration.uri.toString();
      } catch (_) {
        return '/dashboard';
      }
    }
  }

  static List<VisibleAppDestination> resolveDestinations(
    WidgetRef ref, {
    required OwnerWorkspace workspace,
  }) {
    final accessAsync = ref.watch(storeAccessProvider);
    final branchesAsync = ref.watch(branchesProvider);
    final cashierMode = ref.watch(cashierModeProvider);
    return visibleDestinations(
      NavigationContext(
        access: accessAsync.hasError ? null : accessAsync.value,
        branches: branchesAsync.asData?.value,
        isRekapKasEnabled: FeatureFlags.isRekapKasEnabled,
        isAttendanceEnabled: FeatureFlags.isAbsensiEnabled,
        hasEmailMembers: ref.watch(hasEmailMembersProvider),
        isCashierMode: cashierMode,
        workspace: workspace,
      ),
    );
  }

  static void showLockedSnackBar(BuildContext context, String title) {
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
        backgroundColor: AppColors.primary,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusSm),
        ),
      ),
    );
  }

  static void goToDestination(
    BuildContext context,
    WidgetRef ref,
    String targetRoute, {
    bool isPush = false,
  }) {
    if (targetRoute == '/business') {
      ref.read(workspaceProvider.notifier).enterPusat();
    }
    if (isPush) {
      context.push(targetRoute);
    } else {
      context.go(targetRoute);
    }
  }

  void _navigate(
    BuildContext context,
    WidgetRef ref,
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
      goToDestination(context, ref, targetRoute, isPush: isPush);
    });
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(profileProvider);
    final settings = ref.watch(settingsProvider);
    final cartCount = ref.watch(cartProvider).length;
    final cashierMode = ref.watch(cashierModeProvider);
    final role = ref.watch(currentRoleProvider);
    final isOwner = isOwnerRole(role);
    final workspace = resolveEffectiveWorkspace(
      role: role,
      cashierMode: cashierMode,
      readWorkspace: () => ref.watch(workspaceProvider),
    );
    final activeBranchName =
        (workspace == OwnerWorkspace.outlet && (cashierMode == false || isOwner))
        ? ref.watch(activeBranchNameProvider)
        : null;

    final activeRoute = resolveActiveRoute(context, currentRoute);
    final destinations = resolveDestinations(ref, workspace: workspace);
    final activeUri = Uri.parse(activeRoute);

    return Drawer(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 4,
      shadowColor: AppColors.primary.withValues(alpha: 0.16),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.only(
          topRight: Radius.circular(AppTheme.radius2xl),
          bottomRight: Radius.circular(AppTheme.radius2xl),
        ),
      ),
      child: SafeArea(
        top: false,
        bottom: true,
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            // ─── Header Drawer ───
            _buildDrawerHeader(
              context,
              ref,
              profileAsync,
              settings,
              activeBranchName,
              isPusat: isOwner && workspace == OwnerWorkspace.pusat,
            ),

            // ─── Navigation List ───
            const SizedBox(height: 8),
            for (final group in [
              AppDestinationGroup.main,
              AppDestinationGroup.management,
              AppDestinationGroup.quick,
            ]) ...[
              if (destinations.any((item) => item.destination.group == group))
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
                  ref: ref,
                  icon: item.destination.icon,
                  activeIcon: item.destination.activeIcon,
                  title: item.destination.label,
                  route: item.destination.route!,
                  isActive: item.destination.matches(activeUri),
                  isPush: item.destination.isPush,
                  isLocked: item.isLocked,
                  badgeText: item.destination.route == '/pos' && cartCount > 0
                      ? '$cartCount'
                      : null,
                ),
            ],
            const Divider(),
            _buildDrawerFooter(
              context,
              ref,
              isOwnerPusat:
                  isOwner &&
                  cashierMode != true &&
                  workspace == OwnerWorkspace.pusat,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDrawerHeader(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<dynamic> profileAsync,
    SettingsState settings,
    String? activeBranchName, {
    bool isPusat = false,
  }) {
    final subtitle = isPusat
        ? 'Ringkasan Usaha'
        : (settings.storeName.isNotEmpty ? settings.storeName : 'Toko Utama');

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
                  onTap: () => _navigate(context, ref, '/settings'),
                  borderRadius: BorderRadius.circular(AppTheme.radiusLg),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: profileAsync.when(
                      data: (profile) {
                        final name = profile?.fullName?.trim() ?? '';
                        return _buildProfile(
                          name.isNotEmpty ? name : 'Kasir',
                          subtitle,
                        );
                      },
                      loading: () => _buildProfile('Memuat...', subtitle),
                      error: (_, _) => _buildProfile('Kasir', subtitle),
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Tutup menu',
                style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
                icon: const Icon(
                  Icons.close_rounded,
                  color: AppColors.textSecondary,
                ),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          if (activeBranchName != null) ...[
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
            color: AppColors.primary,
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
          color: AppColors.textSecondary,
          letterSpacing: 0.8,
        ),
      ),
    );
  }

  Widget _buildMenuItem({
    required BuildContext context,
    required WidgetRef ref,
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
          color: isActive ? AppColors.accentSurface : Colors.transparent,
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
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
                showLockedSnackBar(context, title);
                return;
              }
              _navigate(context, ref, route, isPush: isPush);
            },
            borderRadius: BorderRadius.circular(AppTheme.radiusMd),
            hoverColor: AppColors.surfaceMuted,
            highlightColor: AppColors.surfaceMuted,
            splashColor: AppColors.surfaceMuted,
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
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
                        ? AppColors.textSecondary
                        : (isActive
                              ? AppColors.primary
                              : AppColors.textSecondary),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      title,
                      style: GoogleFonts.inter(
                        fontSize: 14,
                        fontWeight: isActive
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: isLocked
                            ? AppColors.textSecondary
                            : (isActive
                                  ? AppColors.primary
                                  : AppColors.textPrimary),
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
                        color: AppColors.surfaceMuted,
                        borderRadius: BorderRadius.circular(AppTheme.spacingXs),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.lock_rounded,
                            size: 10,
                            color: AppColors.textSecondary,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            'Terkunci',
                            style: GoogleFonts.inter(
                              color: AppColors.textSecondary,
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
                        color: AppColors.error,
                        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                      ),
                      child: Text(
                        badgeText,
                        style: GoogleFonts.inter(
                          color: AppColors.onPrimary,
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

  Widget _buildDrawerFooter(
    BuildContext context,
    WidgetRef ref, {
    bool isOwnerPusat = false,
  }) {
    final status = ref.watch(cashRegisterStatusProvider);
    final offline = ref.watch(isOfflineProvider);
    final canOpen = ref.watch(canProvider(Perm.shiftOpen));
    final canClose = ref.watch(canProvider(Perm.shiftClose));
    Widget item(
      IconData icon,
      String label, [
      VoidCallback? onTap,
      String? hint,
    ]) => ListTile(
      minTileHeight: 48,
      leading: Icon(icon),
      title: Text(label),
      subtitle: hint == null ? null : Text(hint),
      enabled: onTap != null,
      onTap: onTap,
    );
    final cashItem = isOwnerPusat
        ? null
        : switch (status.mode) {
      CashRegisterMode.closed ||
      CashRegisterMode.unselected when canOpen => item(
        Icons.point_of_sale_outlined,
        'Buka Kasir',
        offline ? null : () => showOpenCashier(context, ref),
      ),
      CashRegisterMode.open when canClose && status.shift?.isStale != true =>
        item(
          Icons.point_of_sale_outlined,
          'Tutup Kasir',
          offline ? null : () => showCloseCashier(context, status.shift!),
        ),
      CashRegisterMode.openByOther
          when canClose && status.shift?.isStale != true =>
        item(
          Icons.point_of_sale_outlined,
          'Tutup Kasir',
          offline ? null : () => showCloseCashier(context, status.shift!),
          status.occupiedMessage(canClose: true),
        ),
      CashRegisterMode.openByOther when status.shift?.isStale != true =>
        Padding(
          padding: const EdgeInsets.all(16),
          child: CashRegisterNotice(status: status),
        ),
      CashRegisterMode.loading when canOpen => item(
        Icons.point_of_sale_outlined,
        'Memuat status kasir…',
      ),
      CashRegisterMode.error ||
      CashRegisterMode.noActive when canOpen => Padding(
        padding: const EdgeInsets.all(16),
        child: CashRegisterNotice(status: status),
      ),
      _ => null,
    };
    return Column(
      children: [
        ?cashItem,
        if (!isOwnerPusat && status.shift?.isStale == true)
          Padding(
            padding: const EdgeInsets.all(16),
            child: CashRegisterNotice(status: status),
          ),
        item(
          Icons.lock_outline,
          'Kunci layar',
          offline
              ? null
              : () {
                  Scaffold.maybeOf(context)?.closeDrawer();
                  ref.read(lockProvider.notifier).lock();
                },
          offline ? 'Butuh internet untuk membuka kunci.' : null,
        ),
        if (ref.watch(deviceTokenProvider).asData?.value != null)
          item(
            Icons.logout_rounded,
            'Keluar Kasir',
            () => leaveCashier(context, ref),
          ),
        const Padding(
          padding: EdgeInsets.only(bottom: 16),
          child: Text('Etoong POS v1.0.0'),
        ),
      ],
    );
  }
}
