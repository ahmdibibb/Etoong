import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../utils/responsive.dart';
import 'hamburger_button.dart';

/// Tombol kiri AppBar untuk layar yang bisa dibuka lewat `push` maupun
/// langsung dari drawer.
///
/// Tombol kembali muncul saat ada halaman di bawahnya, di tablet maupun ponsel.
/// Hamburger hanya untuk layar tingkat atas di ponsel; tablet tingkat atas tidak
/// memakai tombol karena ada rail permanen.
Widget? appBarNavigationLead(BuildContext context) {
  // GoRouter memutuskan dengan benar untuk layar di dalam ShellRoute. Saat
  // layar dipasang tanpa GoRouter (mis. di test komponen), Navigator dipakai
  // sebagai gantinya supaya helper tetap aman dipanggil.
  final router = GoRouter.maybeOf(context);
  final canPop = router?.canPop() ?? Navigator.of(context).canPop();

  if (canPop) {
    return IconButton(
      tooltip: 'Kembali',
      icon: const Icon(Icons.arrow_back),
      onPressed: () =>
          router != null ? router.pop() : Navigator.of(context).pop(),
    );
  }

  if (context.isTablet) return null;

  return const Padding(
    padding: EdgeInsets.only(left: 8),
    child: AppHamburgerButton(),
  );
}
