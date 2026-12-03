import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../config/app_navigation.dart';
import '../config/app_theme.dart';
import '../features/devices/providers/device_providers.dart';
import '../models/store_member.dart';
import '../providers/rbac_provider.dart';
import '../providers/workspace_provider.dart';
import '../utils/responsive.dart';
import '../widgets/app_drawer.dart';
import '../widgets/branch_employee_header.dart';
import '../widgets/owner_outlet_banner.dart';
import '../widgets/tablet_side_menu.dart';

/// Kerangka aplikasi untuk semua halaman yang butuh navigasi.
///
/// Ponsel memakai drawer geser lewat tombol menu. Tablet memakai menu samping
/// permanen di kiri yang dilebarkan/disempitkan lewat tombol menu (U1).
///
/// Siklus refresh izin bukan milik shell: `PermissionRefreshHost` di atas
/// `MaterialApp.router` yang memilikinya, karena banyak rute berizin berada di
/// luar `ShellRoute`.
class MainShell extends ConsumerStatefulWidget {
  final Widget child;

  const MainShell({super.key, required this.child});

  /// Buka drawer di ponsel, atau lebarkan/sempitkan menu samping di tablet.
  static void openDrawerOf(BuildContext context) {
    if (context.isTablet) {
      toggleTabletMenuOf(context);
      return;
    }
    context
        .findAncestorStateOfType<_MainShellState>()
        ?._scaffoldKey
        .currentState
        ?.openDrawer();
  }

  /// Lebarkan atau sempitkan menu samping tablet milik `MainShell` terdekat.
  static void toggleTabletMenuOf(BuildContext context) {
    context
        .findAncestorStateOfType<_MainShellState>()
        ?._toggleTabletMenu();
  }

  /// Status apakah menu samping tablet sedang dilebarkan.
  static bool isTabletMenuExpandedOf(BuildContext context) {
    return context
            .dependOnInheritedWidgetOfExactType<_TabletMenuScope>()
            ?.expanded ??
        false;
  }

  /// Tutup sidebar drawer milik `MainShell` terdekat dari [context].
  static void closeDrawerOf(BuildContext context) {
    context
        .findAncestorStateOfType<_MainShellState>()
        ?._scaffoldKey
        .currentState
        ?.closeDrawer();
  }

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _TabletMenuScope extends InheritedWidget {
  const _TabletMenuScope({required this.expanded, required super.child});

  final bool expanded;

  @override
  bool updateShouldNotify(_TabletMenuScope oldWidget) =>
      expanded != oldWidget.expanded;
}

class _MainShellState extends ConsumerState<MainShell> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  bool _tabletMenuExpanded = false;
  bool _exitDialogOpen = false;

  void _toggleTabletMenu() {
    setState(() => _tabletMenuExpanded = !_tabletMenuExpanded);
  }

  Future<void> _handleBack() async {
    if (_scaffoldKey.currentState?.isDrawerOpen == true) {
      _scaffoldKey.currentState?.closeDrawer();
      return;
    }

    final router = GoRouter.maybeOf(context);
    if (router != null && router.canPop()) {
      router.pop();
      return;
    }

    final rawPath = GoRouterState.of(context).uri.path;
    final currentPath = rawPath == '/' ? '/dashboard' : rawPath;
    final access =
        ref.read(storeAccessProvider).asData?.value ?? StoreAccess.empty;
    final role = ref.read(currentRoleProvider);
    final cashierMode = ref.read(cashierModeProvider);
    final workspace = resolveEffectiveWorkspace(
      role: role,
      cashierMode: cashierMode,
      readWorkspace: () => ref.read(workspaceProvider),
    );
    final home = homeRouteFor(access, workspace: workspace);

    if (currentPath != home) {
      router?.go(home);
      return;
    }

    if (_exitDialogOpen) return;
    _exitDialogOpen = true;
    try {
      final shouldExit = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          scrollable: true,
          title: const Text('Keluar dari aplikasi?'),
          content: const Text(
            'Data tetap tersimpan. Pilih Kunci layar bila hanya meninggalkan perangkat sebentar.',
          ),
          actions: [
            TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Batal'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Keluar'),
            ),
          ],
        ),
      );
      if (shouldExit == true && mounted) {
        await SystemNavigator.pop();
      }
    } finally {
      _exitDialogOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).uri.toString();
    final isTablet = context.isTablet;

    final theme = Theme.of(context);
    final overlayStyle = theme.brightness == Brightness.light
        ? SystemUiOverlayStyle.dark
        : SystemUiOverlayStyle.light;

    final contentColumn = Column(
      children: [
        if (!isTablet) const BranchEmployeeHeader(),
        const OwnerOutletBanner(),
        Expanded(
          child: Builder(
            builder: (context) => MediaQuery.removePadding(
              context: context,
              removeTop: true,
              child: widget.child,
            ),
          ),
        ),
      ],
    );

    final tabletContent = AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayStyle,
      child: SafeArea(
        left: false,
        right: false,
        bottom: false,
        child: contentColumn,
      ),
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBack();
      },
      child: Scaffold(
        key: _scaffoldKey,
        backgroundColor: AppColors.bg,
        drawer: isTablet ? null : AppDrawer(currentRoute: location),
        drawerEdgeDragWidth: isTablet ? 0.0 : 40.0,
        body: isTablet
            ? _TabletMenuScope(
                expanded: _tabletMenuExpanded,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TabletSideMenu(
                      currentRoute: location,
                      expanded: _tabletMenuExpanded,
                    ),
                    const VerticalDivider(
                      width: 1,
                      thickness: 1,
                      color: AppColors.border,
                    ),
                    Expanded(
                      child: MediaQuery.removePadding(
                        context: context,
                        removeLeft: true,
                        child: tabletContent,
                      ),
                    ),
                  ],
                ),
              )
            : contentColumn,
      ),
    );
  }
}
