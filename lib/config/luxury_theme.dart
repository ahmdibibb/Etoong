import 'package:flutter/material.dart';

/// Shared luxury dark color palette used across the entire app.
/// Based on dark slate background + gold accents design system.
class LuxTheme {
  // ─── Backgrounds ───
  static const Color bg = Color(0xFF1E232D);
  static const Color bgDark = Color(0xFF151921);
  static const Color surface = Color(0xFF2A303D);
  static const Color surfaceLight = Color(0xFF323846);

  // ─── Borders ───
  static const Color border = Color(0xFF3A4151);
  static const Color borderLight = Color(0xFF4A5161);

  // ─── Gold Accents ───
  static const Color goldLight = Color(0xFFE8D2A6);
  static const Color goldBase = Color(0xFFC8A97E);
  static const Color goldDark = Color(0xFF8A6F4E);

  // ─── Text ───
  static const Color textPrimary = Color(0xFFF8F9FA);
  static const Color textSecondary = Color(0xFFA0AABF);
  static const Color textMuted = Color(0xFF6B7589);

  // ─── Status ───
  static const Color success = Color(0xFF22C55E);
  static const Color successDim = Color(0xFF15341F);
  static const Color info = Color(0xFF3B82F6);
  static const Color infoDim = Color(0xFF1A2744);
  static const Color error = Color(0xFFEF4444);
  static const Color warning = Color(0xFFF59E0B);

  // ─── Revenue Card Gradient ───
  static const List<Color> revenueGradient = [
    Color(0xFFB89B72),
    Color(0xFF755D3E),
    Color(0xFF30281E),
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
          ? [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.2),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ]
          : null,
    );
  }
}
