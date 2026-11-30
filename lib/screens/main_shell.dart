import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../config/app_theme.dart';
import '../widgets/app_drawer.dart';
import '../widgets/branch_employee_header.dart';

/// Kerangka aplikasi untuk semua halaman yang butuh navigasi.
///
/// Ponsel dan tablet memakai satu drawer yang dibuka lewat tombol menu dan
/// menutup sendiri setelah memilih tujuan. Rail permanen dihapus: di tablet ia
/// memakan lebar layar kasir dan label panjang terpotong.
///
/// Siklus refresh izin bukan milik shell: `PermissionRefreshHost` di atas
/// `MaterialApp.router` yang memilikinya, karena banyak rute berizin berada di
/// luar `ShellRoute`.
class MainShell extends StatefulWidget {
  final Widget child;

  const MainShell({super.key, required this.child});

  /// Buka sidebar drawer milik `MainShell` terdekat dari [context].
  static void openDrawerOf(BuildContext context) {
    context
        .findAncestorStateOfType<_MainShellState>()
        ?._scaffoldKey
        .currentState
        ?.openDrawer();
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

class _MainShellState extends State<MainShell> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).uri.toString();

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: AppColors.bg,
      drawer: AppDrawer(currentRoute: location),
      drawerEdgeDragWidth: 40.0,
      body: Column(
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
      ),
    );
  }
}
