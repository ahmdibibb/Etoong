import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../config/app_theme.dart';
import '../utils/responsive.dart';
import '../widgets/app_drawer.dart';
import '../widgets/branch_employee_header.dart';
import '../widgets/tablet_side_menu.dart';

/// Kerangka aplikasi untuk semua halaman yang butuh navigasi.
///
/// Ponsel memakai drawer geser lewat tombol menu. Tablet memakai menu samping
/// permanen di kiri yang dilebarkan/disempitkan lewat tombol menu (U1).
///
/// Siklus refresh izin bukan milik shell: `PermissionRefreshHost` di atas
/// `MaterialApp.router` yang memilikinya, karena banyak rute berizin berada di
/// luar `ShellRoute`.
class MainShell extends StatefulWidget {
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
  State<MainShell> createState() => _MainShellState();
}

class _TabletMenuScope extends InheritedWidget {
  const _TabletMenuScope({required this.expanded, required super.child});

  final bool expanded;

  @override
  bool updateShouldNotify(_TabletMenuScope oldWidget) =>
      expanded != oldWidget.expanded;
}

class _MainShellState extends State<MainShell> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  bool _tabletMenuExpanded = false;

  void _toggleTabletMenu() {
    setState(() => _tabletMenuExpanded = !_tabletMenuExpanded);
  }

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).uri.toString();
    final isTablet = context.isTablet;

    final contentColumn = Column(
      children: [
        const BranchEmployeeHeader(),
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

    return Scaffold(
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
                      child: contentColumn,
                    ),
                  ),
                ],
              ),
            )
          : contentColumn,
    );
  }
}
