import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../config/app_theme.dart';
import '../utils/responsive.dart';
import '../widgets/app_drawer.dart';
import '../widgets/app_nav_rail.dart';

/// Kerangka aplikasi untuk semua halaman yang butuh navigasi.
///
/// Ponsel memakai drawer seperti sebelumnya. Tablet memakai rail permanen di
/// kiri supaya layar kasir tidak tertutup panel navigasi.
///
/// Siklus refresh izin bukan milik shell: `PermissionRefreshHost` di atas
/// `MaterialApp.router` yang memilikinya, karena banyak rute berizin berada di
/// luar `ShellRoute`.
class MainShell extends StatelessWidget {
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
            Expanded(child: child),
          ],
        ),
      );
    }

    return Scaffold(
      key: MainShell.scaffoldKey,
      backgroundColor: AppColors.bg,
      drawer: AppDrawer(currentRoute: location),
      drawerEdgeDragWidth: 40.0,
      body: child,
    );
  }
}
