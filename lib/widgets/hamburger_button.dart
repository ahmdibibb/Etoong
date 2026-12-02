import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../config/app_theme.dart';
import '../providers/cart_provider.dart';
import '../screens/main_shell.dart';
import '../utils/responsive.dart';

/// Membuka drawer di ponsel atau melebarkan/menyempitkan menu samping tablet.
void openAppDrawer(BuildContext context) {
  if (context.isTablet) {
    MainShell.toggleTabletMenuOf(context);
    return;
  }
  final scaffold = Scaffold.maybeOf(context);
  if (scaffold != null && scaffold.hasDrawer) {
    scaffold.openDrawer();
    return;
  }
  MainShell.openDrawerOf(context);
}

/// Tombol Hamburger Menu modern dengan indikator badge jika ada item di keranjang.
class AppHamburgerButton extends ConsumerWidget {
  final Color? backgroundColor;
  final Color? iconColor;
  final double size;
  final VoidCallback? onPressed;

  /// Titik merah bila keranjang berisi. Layar yang tidak berurusan dengan
  /// keranjang (pembelian, opname, shift) mematikannya.
  final bool showCartBadge;

  const AppHamburgerButton({
    super.key,
    this.backgroundColor,
    this.iconColor,
    this.size = 48,
    this.onPressed,
    this.showCartBadge = true,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cartCount = showCartBadge ? ref.watch(cartProvider).length : 0;
    final expanded =
        context.isTablet && MainShell.isTabletMenuExpandedOf(context);
    final label = expanded ? 'Sempitkan menu' : 'Buka menu';

    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        label: label,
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
