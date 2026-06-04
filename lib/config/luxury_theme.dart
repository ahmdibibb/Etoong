import 'package:flutter/material.dart';

/// Refactored to Light Theme (Dashboard styling) while retaining 'LuxTheme' naming via typedef to avoid breaking existing imports.
class AppColors {
  // ─── Backgrounds ───
  static const Color bg = Color(0xFFF7F9FB); 
  static const Color bgDark = Colors.white; 
  static const Color surface = Colors.white;
  static const Color surfaceLight = Color(0xFFF3F4F6);

  // ─── Borders ───
  static const Color border = Color(0xFFE5E7EB);
  static const Color borderLight = Color(0xFFD1D5DB);

  // ─── Primary Accents (Replacing Gold with Navy Blue) ───
  static const Color goldLight = Color(0xFF324A76); 
  static const Color goldBase = Color(0xFF1A2B48); 
  static const Color goldDark = Color(0xFF0F1E36);

  // ─── Text ───
  static const Color textPrimary = Color(0xFF1A2B48); 
  static const Color textSecondary = Color(0xFF6B7280); 
  static const Color textMuted = Color(0xFF9CA3AF);

  // ─── Status ───
  static const Color success = Color(0xFF22C55E);
  static const Color successDim = Color(0xFFDCFCE7);
  static const Color info = Color(0xFF3B82F6);
  static const Color infoDim = Color(0xFFDBEAFE);
  static const Color error = Color(0xFFEF4444);
  static const Color warning = Color(0xFFF59E0B);

  // ─── Revenue Card Gradient (Blue tones instead of gold/brown) ───
  static const List<Color> revenueGradient = [
    Color(0xFF324A76),
    Color(0xFF1A2B48),
    Color(0xFF0F1E36),
  ];

  // ─── Common Card Decoration ───
  static BoxDecoration cardDecoration({
    double radius = 16,
    bool withShadow = true,
  }) {
    return BoxDecoration(
      color: surface,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: border),
      boxShadow: withShadow
          ? const [
              BoxShadow(
                color: Color(0x0A000000), // Very slight shadow (4%)
                blurRadius: 16,
                offset: Offset(0, 4),
              ),
            ]
          : null,
    );
  }
}

@Deprecated('Use AppColors instead')
typedef LuxTheme = AppColors;

