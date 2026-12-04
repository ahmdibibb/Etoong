import 'package:etoong/config/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import '../support/contrast.dart';

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('nilai hex token DESIGN.md', () {
    test('warna utama, netral, semantik, dan grafik sesuai DESIGN.md', () {
      expect(AppColors.primary, const Color(0xFF1A2B48));
      expect(AppColors.primaryHover, const Color(0xFF0F1E36));
      expect(AppColors.primarySoft, const Color(0xFF324A76));
      expect(AppColors.onPrimary, const Color(0xFFFFFFFF));
      expect(AppColors.accent, const Color(0xFF2563EB));
      expect(AppColors.accentSurface, const Color(0xFFEFF6FF));
      expect(AppColors.onAccent, const Color(0xFFFFFFFF));
      expect(AppColors.bg, const Color(0xFFF7F9FB));
      expect(AppColors.surface, const Color(0xFFFFFFFF));
      expect(AppColors.surfaceMuted, const Color(0xFFF1F5F9));
      expect(AppColors.textPrimary, const Color(0xFF1A2B48));
      expect(AppColors.textSecondary, const Color(0xFF5B6475));
      expect(AppColors.border, const Color(0xFFE5E7EB));
      expect(AppColors.success, const Color(0xFF16A34A));
      expect(AppColors.successSurface, const Color(0xFFDCFCE7));
      expect(AppColors.onSuccessSurface, const Color(0xFF166534));
      expect(AppColors.warning, const Color(0xFFD97706));
      expect(AppColors.warningSurface, const Color(0xFFFEF3C7));
      expect(AppColors.onWarningSurface, const Color(0xFF78350F));
      expect(AppColors.error, const Color(0xFFDC2626));
      expect(AppColors.errorSurface, const Color(0xFFFEE2E2));
      expect(AppColors.onErrorSurface, const Color(0xFF991B1B));
      expect(AppColors.info, const Color(0xFF0284C7));
      expect(AppColors.infoSurface, const Color(0xFFE0F2FE));
      expect(AppColors.onInfoSurface, const Color(0xFF075985));
      expect(AppColors.chartMuted, const Color(0xFFDBEAFE));
      expect(AppColors.chartSeries2, const Color(0xFFD97706));

      expect(AppTheme.radiusSm, 8.0);
      expect(AppTheme.radiusMd, 10.0);
      expect(AppTheme.radiusLg, 12.0);
      expect(AppTheme.radiusXl, 16.0);
      expect(AppTheme.radius2xl, 24.0);
      expect(AppTheme.radiusFull, 999.0);
    });
  });

  group('kontras warna teks pada tema', () {
    test('teks utama dan sekunder terbaca di atas semua permukaan terang', () {
      for (final foreground in [AppColors.textPrimary, AppColors.textSecondary]) {
        for (final background in [
          AppColors.surface,
          AppColors.bg,
          AppColors.surfaceMuted,
          AppColors.accentSurface,
        ]) {
          expect(
            contrastRatio(foreground, background),
            greaterThanOrEqualTo(4.5),
            reason: '$foreground di atas $background',
          );
        }
      }
    });

    test('pasangan teks di atas primary, accent, dan status surface >= 4.5:1', () {
      final pairs = <(Color fg, Color bg, String label)>[
        (AppColors.onPrimary, AppColors.primary, 'onPrimary/primary'),
        (AppColors.onPrimary, AppColors.primaryHover, 'onPrimary/primaryHover'),
        (AppColors.onPrimary, AppColors.primarySoft, 'onPrimary/primarySoft'),
        (AppColors.onAccent, AppColors.accent, 'onAccent/accent'),
        (AppColors.accent, AppColors.surface, 'accent/surface'),
        (AppColors.accent, AppColors.accentSurface, 'accent/accentSurface'),
        (AppColors.onSuccessSurface, AppColors.successSurface, 'onSuccessSurface/successSurface'),
        (AppColors.onSuccessSurface, AppColors.surface, 'onSuccessSurface/surface'),
        (AppColors.onWarningSurface, AppColors.warningSurface, 'onWarningSurface/warningSurface'),
        (AppColors.onWarningSurface, AppColors.surface, 'onWarningSurface/surface'),
        (AppColors.onErrorSurface, AppColors.errorSurface, 'onErrorSurface/errorSurface'),
        (AppColors.onErrorSurface, AppColors.surface, 'onErrorSurface/surface'),
        (AppColors.error, AppColors.surface, 'error/surface'),
        (AppColors.onInfoSurface, AppColors.infoSurface, 'onInfoSurface/infoSurface'),
        (AppColors.onInfoSurface, AppColors.surface, 'onInfoSurface/surface'),
      ];
      for (final (fg, bg, label) in pairs) {
        expect(
          contrastRatio(fg, bg),
          greaterThanOrEqualTo(4.5),
          reason: label,
        );
      }
    });

    test(
      'label chip punya warna eksplisit dan terbaca pada state default dan aktif',
      () {
        final chip = AppTheme.lightTheme.chipTheme;
        final label = chip.labelStyle?.color;
        final selected = chip.secondaryLabelStyle?.color;
        expect(
          label,
          isNotNull,
          reason: 'tanpa warna eksplisit teks chip pudar',
        );
        expect(selected, isNotNull);
        expect(
          contrastRatio(label!, chip.backgroundColor!),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          contrastRatio(label, AppColors.surface),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          contrastRatio(selected!, chip.selectedColor!),
          greaterThanOrEqualTo(4.5),
        );
      },
    );
  });

  group('properti ThemeData global dan helper angka', () {
    test('CardTheme datar, radius 12, border 1 dp #E5E7EB, putih', () {
      final card = AppTheme.lightTheme.cardTheme;
      expect(card.elevation, 0);
      expect(card.color, AppColors.surface);
      final shape = card.shape as RoundedRectangleBorder;
      expect(shape.borderRadius, BorderRadius.circular(AppTheme.radiusLg));
      expect(shape.side.width, 1);
      expect(shape.side.color, AppColors.border);
    });

    test('Button themes memakai radius 10, tinggi minimal 48, label-lg', () {
      final theme = AppTheme.lightTheme;
      final styles = <ButtonStyle?>[
        theme.filledButtonTheme.style,
        theme.elevatedButtonTheme.style,
        theme.outlinedButtonTheme.style,
        theme.textButtonTheme.style,
      ];
      for (final style in styles) {
        expect(style, isNotNull);
        final minSize = style!.minimumSize?.resolve({});
        expect(minSize?.height, greaterThanOrEqualTo(48));
        final shape = style.shape?.resolve({}) as RoundedRectangleBorder;
        expect(shape.borderRadius, BorderRadius.circular(AppTheme.radiusMd));
        final textStyle = style.textStyle?.resolve({});
        expect(textStyle?.fontSize, 14);
        expect(textStyle?.fontWeight, FontWeight.w600);
      }
      expect(
        theme.filledButtonTheme.style!.backgroundColor?.resolve({}),
        AppColors.primary,
      );
      expect(
        theme.elevatedButtonTheme.style!.backgroundColor?.resolve({}),
        AppColors.primary,
      );
      expect(
        theme.outlinedButtonTheme.style!.foregroundColor?.resolve({}),
        AppColors.primary,
      );
      expect(
        theme.textButtonTheme.style!.foregroundColor?.resolve({}),
        AppColors.primary,
      );
    });

    test('InputDecorationTheme, ChipTheme, Divider, Dialog, BottomSheet sesuai DESIGN.md', () {
      final theme = AppTheme.lightTheme;
      final input = theme.inputDecorationTheme;
      final border = input.border as OutlineInputBorder;
      final focused = input.focusedBorder as OutlineInputBorder;
      expect(border.borderRadius, BorderRadius.circular(AppTheme.radiusMd));
      expect(border.borderSide.color, AppColors.border);
      expect(focused.borderRadius, BorderRadius.circular(AppTheme.radiusMd));
      expect(focused.borderSide.color, AppColors.primary);
      expect(focused.borderSide.width, 2);

      final chip = theme.chipTheme;
      expect(chip.backgroundColor, AppColors.surfaceMuted);
      expect(chip.selectedColor, AppColors.primary);
      expect(theme.materialTapTargetSize, MaterialTapTargetSize.padded);

      expect(theme.dividerTheme.color, AppColors.border);
      expect(theme.dividerTheme.thickness, 1);

      final dialogShape = theme.dialogTheme.shape as RoundedRectangleBorder;
      expect(dialogShape.borderRadius, BorderRadius.circular(AppTheme.radiusXl));

      final sheetShape =
          theme.bottomSheetTheme.shape as RoundedRectangleBorder;
      expect(
        sheetShape.borderRadius,
        const BorderRadius.vertical(top: Radius.circular(AppTheme.radius2xl)),
      );
    });

    test('AppTextStyles.priceLg, priceMd, dan .tnum menerapkan tabular figures', () {
      expect(AppTextStyles.priceLg.fontSize, 24);
      expect(AppTextStyles.priceLg.fontWeight, FontWeight.w700);
      expect(
        AppTextStyles.priceLg.fontFeatures,
        contains(const FontFeature.tabularFigures()),
      );

      expect(AppTextStyles.priceMd.fontSize, 16);
      expect(AppTextStyles.priceMd.fontWeight, FontWeight.w700);
      expect(
        AppTextStyles.priceMd.fontFeatures,
        contains(const FontFeature.tabularFigures()),
      );

      final base = const TextStyle(fontSize: 14);
      expect(
        base.tnum.fontFeatures,
        contains(const FontFeature.tabularFigures()),
      );
    });
  });
}
