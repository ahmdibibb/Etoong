import 'package:etoong/config/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/contrast.dart';

void main() {
  group('kontras warna teks pada tema', () {
    test(
      'teks redup dan teks sekunder terbaca di atas putih dan latar app',
      () {
        for (final foreground in [
          AppColors.textMuted,
          AppColors.textSecondary,
        ]) {
          for (final background in [AppColors.surface, AppColors.bg]) {
            expect(
              contrastRatio(foreground, background),
              greaterThanOrEqualTo(4.5),
              reason: '$foreground di atas $background',
            );
          }
        }
      },
    );

    test(
      'label chip punya warna eksplisit dan terbaca di semua latar chip',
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
        for (final background in [
          chip.backgroundColor!,
          chip.selectedColor!,
          AppColors.surfaceMuted,
          AppColors.surface,
        ]) {
          expect(contrastRatio(label!, background), greaterThanOrEqualTo(4.5));
          expect(
            contrastRatio(selected!, background),
            greaterThanOrEqualTo(4.5),
          );
        }
      },
    );
  });
}
