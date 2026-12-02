import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../config/app_navigation.dart';
import '../config/app_theme.dart';
import '../config/permissions.dart';
import '../features/cash_shift/providers/cash_register_status_provider.dart';
import '../features/cash_shift/widgets/cash_register_actions.dart';
import '../features/devices/providers/device_providers.dart';
import '../features/lock/providers/lock_provider.dart';
import '../providers/cart_provider.dart';
import '../providers/connectivity_provider.dart';
import '../providers/rbac_provider.dart';
import '../providers/workspace_provider.dart';
import '../screens/pos/widgets/open_cash_register_popup.dart';
import 'app_drawer.dart';

/// Menu samping permanen untuk tablet di sisi kiri `MainShell` (U1).
///
/// Memakai sumber tujuan yang sama dengan `AppDrawer` (`visibleDestinations`
/// + `ownerWorkspace`) tanpa menduplikasi aturan visibilitas. Daftar tujuan
/// digulir sendiri di dalam panel, sedangkan panel dan footer tetap di tempat.
class TabletSideMenu extends ConsumerWidget {
  const TabletSideMenu({
    super.key,
    required this.currentRoute,
    required this.expanded,
  });

  final String currentRoute;
  final bool expanded;

  static const double narrowWidth = 72.0;
  static const double expandedWidth = 236.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role = ref.watch(currentRoleProvider);
    final cashierMode = ref.watch(cashierModeProvider);
    final workspace = resolveEffectiveWorkspace(
      role: role,
      cashierMode: cashierMode,
      readWorkspace: () => ref.watch(workspaceProvider),
    );
    final destinations = AppDrawer.resolveDestinations(
      ref,
      workspace: workspace,
    );
    final navItems = destinations
        .where((item) => item.destination.action == AppDestinationAction.navigate)
        .toList();
    final activeUri = Uri.parse(
      AppDrawer.resolveActiveRoute(context, currentRoute),
    );
    final cartCount = ref.watch(cartProvider).length;
    final isOwnerPusat =
        isOwnerRole(role) &&
        cashierMode != true &&
        workspace == OwnerWorkspace.pusat;
    final disableAnim = MediaQuery.disableAnimationsOf(context);

    return AnimatedContainer(
      key: const ValueKey('tablet-side-menu'),
      duration: disableAnim ? Duration.zero : const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      width: expanded ? expandedWidth : narrowWidth,
      color: AppColors.surface,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Hanya tampilkan label teks setelah lebar animasi cukup, agar
          // frame transisi antara sempit (72) dan lebar (236) tidak overflow.
          final showExpanded = expanded && constraints.maxWidth >= 150;
          return SafeArea(
            right: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    children: [
                      for (final group in const [
                        AppDestinationGroup.main,
                        AppDestinationGroup.management,
                        AppDestinationGroup.quick,
                      ]) ...[
                        if (navItems.any(
                          (item) => item.destination.group == group,
                        )) ...[
                          if (group != AppDestinationGroup.main)
                            const Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              child: Divider(height: 1, color: AppColors.border),
                            ),
                          if (showExpanded)
                            _GroupTitle(
                              title: switch (group) {
                                AppDestinationGroup.quick => 'AKSES CEPAT',
                                AppDestinationGroup.management => 'PENGELOLAAN',
                                _ => 'MENU UTAMA',
                              },
                            ),
                        ],
                        for (final item in navItems.where(
                          (item) => item.destination.group == group,
                        ))
                          _SideMenuItem(
                            item: item,
                            expanded: showExpanded,
                            isActive: item.destination.matches(activeUri),
                            badgeCount:
                                item.destination.route == '/pos'
                                    ? cartCount
                                    : 0,
                            onTap: () {
                              if (item.isLocked) {
                                AppDrawer.showLockedSnackBar(
                                  context,
                                  item.destination.label,
                                );
                                return;
                              }
                              AppDrawer.goToDestination(
                                context,
                                ref,
                                item.destination.route!,
                                isPush: item.destination.isPush,
                              );
                            },
                          ),
                      ],
                    ],
                  ),
                ),
                const Divider(height: 1, color: AppColors.border),
                _SideMenuFooter(
                  expanded: showExpanded,
                  isOwnerPusat: isOwnerPusat,
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _GroupTitle extends StatelessWidget {
  const _GroupTitle({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 12, 4),
      child: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: GoogleFonts.inter(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: const Color(0xFF475569),
          letterSpacing: 0.7,
        ),
      ),
    );
  }
}

class _SideMenuItem extends StatelessWidget {
  const _SideMenuItem({
    required this.item,
    required this.expanded,
    required this.isActive,
    required this.badgeCount,
    required this.onTap,
  });

  final VisibleAppDestination item;
  final bool expanded;
  final bool isActive;
  final int badgeCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dest = item.destination;
    final locked = item.isLocked;
    final iconColor = locked
        ? const Color(0xFF64748B)
        : (isActive ? AppColors.goldBase : const Color(0xFF334155));
    final labelColor = locked
        ? const Color(0xFF64748B)
        : (isActive ? AppColors.goldBase : const Color(0xFF1E293B));

    Widget iconWidget = Icon(
      isActive ? dest.activeIcon : dest.icon,
      size: 22,
      color: iconColor,
    );
    if (badgeCount > 0) {
      iconWidget = Badge(
        backgroundColor: const Color(0xFFDC2626),
        label: Text(
          '$badgeCount',
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
        child: iconWidget,
      );
    }

    final content = Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          padding: EdgeInsets.symmetric(
            horizontal: expanded ? 10 : 0,
            vertical: 8,
          ),
          decoration: BoxDecoration(
            color: isActive
                ? AppColors.goldBase.withValues(alpha: 0.10)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            border: isActive
                ? Border.all(
                    color: AppColors.goldBase.withValues(alpha: 0.25),
                  )
                : null,
          ),
          child: expanded
              ? Row(
                  children: [
                    if (isActive)
                      Container(
                        width: 3,
                        height: 22,
                        margin: const EdgeInsets.only(right: 8),
                        decoration: BoxDecoration(
                          color: AppColors.goldBase,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    iconWidget,
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        dest.label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 13.5,
                          fontWeight:
                              isActive ? FontWeight.w700 : FontWeight.w500,
                          color: labelColor,
                        ),
                      ),
                    ),
                    if (locked)
                      const Padding(
                        padding: EdgeInsets.only(left: 4),
                        child: Icon(
                          Icons.lock_rounded,
                          size: 14,
                          color: Color(0xFF64748B),
                        ),
                      ),
                  ],
                )
              : Center(child: iconWidget),
        ),
      ),
    );

    return Semantics(
      selected: isActive,
      button: true,
      label: dest.label,
      child: Tooltip(
        message: dest.label,
        child: content,
      ),
    );
  }
}

class _SideMenuFooter extends ConsumerWidget {
  const _SideMenuFooter({
    required this.expanded,
    this.isOwnerPusat = false,
  });

  final bool expanded;
  final bool isOwnerPusat;

  void _showNoticeDialog(BuildContext context, CashRegisterStatus status) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: const Text('Status Kasir'),
        content: CashRegisterNotice(status: status),
        actions: [
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(cashRegisterStatusProvider);
    final offline = ref.watch(isOfflineProvider);
    final canOpen = ref.watch(canProvider(Perm.shiftOpen));
    final canClose = ref.watch(canProvider(Perm.shiftClose));
    final hasDeviceToken =
        ref.watch(deviceTokenProvider).asData?.value != null;

    Widget actionTile({
      required IconData icon,
      required String label,
      required VoidCallback? onTap,
      String? subtitle,
      Color? iconColor,
    }) {
      final effectiveColor = onTap == null
          ? const Color(0xFF94A3B8)
          : (iconColor ?? const Color(0xFF334155));
      if (!expanded) {
        return Semantics(
          button: true,
          enabled: onTap != null,
          label: label,
          child: Tooltip(
            message: subtitle != null ? '$label: $subtitle' : label,
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                alignment: Alignment.center,
                child: Icon(icon, size: 22, color: effectiveColor),
              ),
            ),
          ),
        );
      }

      return Semantics(
        button: true,
        enabled: onTap != null,
        label: label,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              children: [
                Icon(icon, size: 20, color: effectiveColor),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: onTap == null
                              ? const Color(0xFF64748B)
                              : const Color(0xFF1E293B),
                        ),
                      ),
                      if (subtitle != null)
                        Text(
                          subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            color: const Color(0xFF475569),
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

    Widget noticeWidget() {
      if (!expanded) {
        return actionTile(
          icon: Icons.warning_amber_rounded,
          label: 'Status kasir perlu perhatian',
          iconColor: AppColors.warningOn,
          onTap: () => _showNoticeDialog(context, status),
        );
      }
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: CashRegisterNotice(status: status),
      );
    }

    final Widget? cashItem = isOwnerPusat
        ? null
        : switch (status.mode) {
      CashRegisterMode.closed ||
      CashRegisterMode.unselected when canOpen => actionTile(
        icon: Icons.point_of_sale_outlined,
        label: 'Buka Kasir',
        onTap: offline ? null : () => showOpenCashier(context, ref),
      ),
      CashRegisterMode.open when canClose && status.shift?.isStale != true =>
        actionTile(
          icon: Icons.point_of_sale_outlined,
          label: 'Tutup Kasir',
          onTap: offline ? null : () => showCloseCashier(context, status.shift!),
        ),
      CashRegisterMode.openByOther
          when canClose && status.shift?.isStale != true =>
        actionTile(
          icon: Icons.point_of_sale_outlined,
          label: 'Tutup Kasir',
          subtitle: status.occupiedMessage(canClose: true),
          onTap: offline ? null : () => showCloseCashier(context, status.shift!),
        ),
      CashRegisterMode.openByOther when status.shift?.isStale != true =>
        noticeWidget(),
      CashRegisterMode.loading when canOpen => actionTile(
        icon: Icons.point_of_sale_outlined,
        label: 'Memuat status kasir…',
        onTap: null,
      ),
      CashRegisterMode.error ||
      CashRegisterMode.noActive when canOpen => noticeWidget(),
      _ => null,
    };

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.42,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ?cashItem,
            if (!isOwnerPusat && status.shift?.isStale == true) noticeWidget(),
            actionTile(
              icon: Icons.lock_outline,
              label: 'Kunci layar',
              subtitle: offline ? 'Butuh internet untuk membuka kunci.' : null,
              onTap: offline ? null : () => ref.read(lockProvider.notifier).lock(),
            ),
            if (hasDeviceToken)
              actionTile(
                icon: Icons.logout_rounded,
                label: 'Keluar Kasir',
                onTap: () => leaveCashier(context, ref),
              ),
          ],
        ),
      ),
    );
  }
}
