import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../config/app_theme.dart';
import '../providers/cart_provider.dart';
import '../screens/main_shell.dart';
import '../utils/responsive.dart';

/// Membuka drawer secara aman dari context manapun,
/// baik dari scaffold lokal maupun Scaffold milik MainShell.
void openAppDrawer(BuildContext context) {
  // Di tablet navigasi sudah permanen di rail kiri, jadi tidak ada drawer.
  if (context.isTablet) return;
  final scaffold = Scaffold.maybeOf(context);
  if (scaffold != null && scaffold.hasDrawer) {
    scaffold.openDrawer();
    return;
  }
  MainShell.openDrawer();
}

/// Tombol Hamburger Menu modern dengan indikator badge jika ada item di keranjang.
class AppHamburgerButton extends ConsumerWidget {
  final Color? backgroundColor;
  final Color? iconColor;
  final double size;
  final VoidCallback? onPressed;

  const AppHamburgerButton({
    super.key,
    this.backgroundColor,
    this.iconColor,
    this.size = 42,
    this.onPressed,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Di tablet drawer tidak ada: jangan baca provider apa pun, karena tombol
    // ini hanya mengembalikan ruang kosong.
    if (context.isTablet) return const SizedBox.shrink();

    final cartCount = ref.watch(cartProvider).length;

    return Tooltip(
      message: 'Buka menu',
      child: Semantics(
        button: true,
        label: 'Buka menu',
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onPressed ?? () => openAppDrawer(context),
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                color: backgroundColor ?? Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE5E7EB), width: 1),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x0A000000),
                    blurRadius: 8,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Icon(
                    Icons.menu_rounded,
                    color: iconColor ?? AppColors.textPrimary,
                    size: size * 0.55,
                  ),
                  if (cartCount > 0)
                    Positioned(
                      top: 7,
                      right: 7,
                      child: Container(
                        width: 9,
                        height: 9,
                        decoration: BoxDecoration(
                          color: AppColors.error,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 1.5),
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
