import 'package:flutter/material.dart';
import 'cart_colors.dart';

class CartTabletFrame extends StatelessWidget {
  const CartTabletFrame({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CartColors.bg,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: child,
        ),
      ),
    );
  }
}
