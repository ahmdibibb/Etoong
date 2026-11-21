import 'package:flutter/material.dart';

import '../config/app_theme.dart';

/// Latar untuk isi sheet yang dibuka lewat `showAdaptiveSheet`.
///
/// `showAdaptiveSheet` memakai latar transparan supaya tiap sheet boleh
/// menentukan bentuknya sendiri. Sheet yang tidak membawa latar akan tampil
/// melayang di atas lapisan gelap dengan teks nyaris tak terbaca. Bungkus isi
/// sheet dengan widget ini bila ia tidak punya latar sendiri.
class SheetSurface extends StatelessWidget {
  const SheetSurface({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: const BorderRadius.vertical(
        top: Radius.circular(AppTheme.radiusLg),
      ),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(top: false, child: child),
    );
  }
}
