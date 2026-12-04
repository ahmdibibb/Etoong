import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppColors {
  // ─── Backgrounds ───
  static const Color bg = Color(0xFFF7F9FB);
  static const Color bgDark = Colors.white;
  static const Color surface = Colors.white;
  static const Color surfaceLight = Color(0xFFF3F4F6);

  // ─── Borders ───
  static const Color border = Color(0xFFE5E7EB);
  static const Color borderLight = Color(0xFFD1D5DB);

  // ─── Primary Accents (Navy Blue) ───
  static const Color primarySoft = Color(0xFF324A76);
  static const Color primary = Color(0xFF1A2B48);
  static const Color primaryHover = Color(0xFF0F1E36);

  // ─── Text ───
  static const Color textPrimary = Color(0xFF1A2B48);
  static const Color textSecondary = Color(0xFF6B7280);
  // Dinaikkan dari 0xFF9CA3AF (2,54:1 di atas putih). 0xFF6B7280 mencapai
  // 4,83:1 di atas putih dan 4,58:1 di atas latar aplikasi, sehingga petunjuk
  // isian dan teks pendukung terbaca.
  static const Color textMuted = Color(0xFF6B7280);

  // ─── Status ───
  static const Color success = Color(0xFF22C55E);
  static const Color successDim = Color(0xFFDCFCE7);
  static const Color info = Color(0xFF3B82F6);
  static const Color infoDim = Color(0xFFDBEAFE);
  static const Color error = Color(0xFFEF4444);
  static const Color errorText = Color(0xFFB91C1C);
  static const Color warning = Color(0xFFF59E0B);

  // ─── Revenue Card Gradient ───
  static const List<Color> revenueGradient = [
    Color(0xFF324A76),
    Color(0xFF1A2B48),
    Color(0xFF0F1E36),
  ];

  // ─── Accent Palette (teal, dipakai dashboard & laporan) ───
  static const Color accent = Color(0xFF006782);
  static const Color accentLight = Color(0xFF4AACCF);
  static const Color accentSurface = Color(0xFFD6EBF4);
  static const Color accentMuted = Color(0xFFD4E5F2);
  static const Color accentContainer = Color(0xFFEAF5FF);
  static const Color bgAccent = Color(0xFFF6FAFF);

  // ─── Ink (teks) ───
  static const Color ink = Color(0xFF0E1D27);
  static const Color inkMuted = Color(0xFF8A94A6);

  // ─── Surface tambahan ───
  static const Color surfaceMuted = Color(0xFFF4F8FB);

  // ─── Status tambahan ───
  static const Color warningSurface = Color(0xFFFFDCC0);
  static const Color warningOn = Color(0xFF552E00);
  static const Color unpaid = Color(0xFFF04F5F);
  static const Color unpaidSurface = Color(0xFFFEECEE);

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
                color: Color(0x0A000000),
                blurRadius: 16,
                offset: Offset(0, 4),
              ),
            ]
          : null,
    );
  }
}

class AppTheme {
  // === RESPONSIVE BREAKPOINTS & DIMENSIONS ===
  static const double kTabletBreakpoint = 600.0;
  static const double kLargeTabletBreakpoint = 900.0;
  static const double kDesktopBreakpoint = 1200.0;

  static const double kCartPanelWidth = 380.0;
  static const double kMaxAuthWidth = 420.0;
  static const double kMaxFormWidth = 640.0;
  static const double kMaxSettingsWidth = 960.0;
  static const double kMaxModalWidth = 540.0;
  static const double kMaxPageWidth = 1680.0;

  // === COLORS (Mapped to AppColors) ===
  static const Color background = AppColors.bg;
  static const Color surface = AppColors.surface;
  static const Color surfaceDim = AppColors.surfaceLight;
  static const Color border = AppColors.border;
  static const Color borderDark = AppColors.borderLight;

  static const Color textPrimary = AppColors.textPrimary;
  static const Color textSecondary = AppColors.textSecondary;
  static const Color textMuted = AppColors.textMuted;

  // Primary = Gold (matching luxury dashboard)
  static const Color primary = AppColors.primary;
  static const Color primaryLight = AppColors.primarySoft;
  static const Color primaryDark = AppColors.primaryHover;
  static const Color primarySurface = Color(0xFFE0E7FF); // Light blue surface

  // Dark navy is now standard dark background
  static const Color navyDark = AppColors.bgDark;
  static const Color navyMedium = AppColors.bg;
  static const Color navyLight = AppColors.surface;

  static const Color success = AppColors.success;
  static const Color successSurface = AppColors.successDim;
  static const Color warning = AppColors.warning;
  static const Color warningSurface = Color(0xFFFEF3C7);
  static const Color error = AppColors.error;
  static const Color errorSurface = Color(0xFFFEE2E2);
  static const Color info = AppColors.info;
  static const Color infoSurface = AppColors.infoDim;

  // Chart colors
  static const Color chartPrimary = AppColors.primary;
  static const Color chartSecondary = AppColors.primarySoft;
  static const Color chartGreen = AppColors.success;
  static const Color chartPurple = Color(0xFF9333EA);
  static const Color chartPink = Color(0xFFDB2777);

  // === BORDER RADIUS ===
  static const double radiusSm = 8.0;
  static const double radiusMd = 10.0;
  static const double radiusLg = 12.0;
  static const double radiusXl = 16.0;
  static const double radius2xl = 24.0;

  // === SPACING ===
  static const double spacingXs = 4.0;
  static const double spacingSm = 8.0;
  static const double spacingMd = 16.0;
  static const double spacingLg = 24.0;
  static const double spacingXl = 32.0;

  // === SHADOWS ===
  static List<BoxShadow> get shadowSm => [
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.04),
      blurRadius: 6,
      offset: const Offset(0, 2),
    ),
  ];

  static List<BoxShadow> get shadowMd => [
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.06),
      blurRadius: 12,
      offset: const Offset(0, 4),
    ),
  ];

  static List<BoxShadow> get shadowLg => [
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.08),
      blurRadius: 24,
      offset: const Offset(0, 8),
    ),
  ];

  // === THEME DATA ===
  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: background,
      colorScheme: ColorScheme.fromSeed(
        seedColor: primary,
        brightness: Brightness.light,
        primary: primary,
        onPrimary: Colors.white,
        surface: surface,
        onSurface: textPrimary,
        error: error,
      ),
      textTheme: GoogleFonts.interTextTheme().copyWith(
        headlineLarge: GoogleFonts.inter(
          fontSize: 28,
          fontWeight: FontWeight.w700,
          color: textPrimary,
          letterSpacing: -0.5,
        ),
        headlineMedium: GoogleFonts.inter(
          fontSize: 24,
          fontWeight: FontWeight.w600,
          color: textPrimary,
          letterSpacing: -0.3,
        ),
        headlineSmall: GoogleFonts.inter(
          fontSize: 20,
          fontWeight: FontWeight.w600,
          color: textPrimary,
        ),
        titleLarge: GoogleFonts.inter(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: textPrimary,
        ),
        titleMedium: GoogleFonts.inter(
          fontSize: 16,
          fontWeight: FontWeight.w500,
          color: textPrimary,
        ),
        bodyLarge: GoogleFonts.inter(
          fontSize: 16,
          fontWeight: FontWeight.w400,
          color: textPrimary,
        ),
        bodyMedium: GoogleFonts.inter(
          fontSize: 14,
          fontWeight: FontWeight.w400,
          color: textSecondary,
        ),
        bodySmall: GoogleFonts.inter(
          fontSize: 12,
          fontWeight: FontWeight.w400,
          color: textMuted,
        ),
        labelLarge: GoogleFonts.inter(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: textPrimary,
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: surface,
        elevation: 0,
        scrolledUnderElevation: 1,
        centerTitle: false,
        titleTextStyle: GoogleFonts.inter(
          fontSize: 20,
          fontWeight: FontWeight.w600,
          color: textPrimary,
        ),
        iconTheme: const IconThemeData(color: textPrimary),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusLg),
          side: const BorderSide(color: border, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusSm),
          borderSide: const BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusSm),
          borderSide: const BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusSm),
          borderSide: const BorderSide(color: primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusSm),
          borderSide: const BorderSide(color: error),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        hintStyle: GoogleFonts.inter(fontSize: 14, color: textMuted),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusSm),
          ),
          textStyle: GoogleFonts.inter(
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: textPrimary,
          side: const BorderSide(color: border),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusSm),
          ),
          textStyle: GoogleFonts.inter(
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
      drawerTheme: const DrawerThemeData(
        backgroundColor: Colors.white,
        elevation: 16,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.only(
            topRight: Radius.circular(24),
            bottomRight: Radius.circular(24),
          ),
        ),
      ),
      dividerTheme: const DividerThemeData(color: border, thickness: 1),
      chipTheme: ChipThemeData(
        backgroundColor: surfaceDim,
        selectedColor: primarySurface,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusSm),
        ),
        side: const BorderSide(color: border),
        // Warna label wajib eksplisit: tanpa itu teks chip memakai warna
        // bawaan Material yang nyaris hilang di atas latar terang.
        labelStyle: GoogleFonts.inter(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: textPrimary,
        ),
        secondaryLabelStyle: GoogleFonts.inter(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: textPrimary,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: textPrimary,
        contentTextStyle: GoogleFonts.inter(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: Colors.white,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusSm),
        ),
      ),
    );
  }
}
