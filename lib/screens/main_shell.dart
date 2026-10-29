import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../config/app_theme.dart';
import '../utils/responsive.dart';
import '../widgets/app_drawer.dart';
import '../widgets/app_nav_rail.dart';

/// Kerangka aplikasi untuk semua halaman yang butuh navigasi.
///
/// Ponsel memakai drawer seperti sebelumnya. Tablet memakai rail permanen di
/// kiri supaya layar kasir tidak tertutup panel navigasi.
class MainShell extends ConsumerStatefulWidget {
  final Widget child;

  const MainShell({super.key, required this.child});

  /// Key global untuk mengakses Scaffold dan mengontrol Drawer dari mana saja
  static final GlobalKey<ScaffoldState> scaffoldKey =
      GlobalKey<ScaffoldState>();

  /// Buka sidebar drawer
  static void openDrawer() {
    scaffoldKey.currentState?.openDrawer();
  }

  /// Tutup sidebar drawer
  static void closeDrawer() {
    scaffoldKey.currentState?.closeDrawer();
  }

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell> {
  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).uri.toString();

    if (context.isTablet) {
      return Scaffold(
        backgroundColor: AppColors.bg,
        body: Row(
          children: [
            AppNavRail(currentRoute: location),
            const VerticalDivider(
              width: 1,
              thickness: 1,
              color: AppColors.border,
            ),
            Expanded(child: widget.child),
          ],
        ),
      );
    }

    return Scaffold(
      key: MainShell.scaffoldKey,
      backgroundColor: AppColors.bg,
      drawer: AppDrawer(currentRoute: location),
      drawerEdgeDragWidth: 40.0,
      body: widget.child,
    );
  }
}
