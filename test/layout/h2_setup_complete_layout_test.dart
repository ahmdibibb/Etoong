import 'package:etoong/config/app_theme.dart';
import 'package:etoong/features/business_onboarding/screens/setup_complete_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  for (final size in const [
    Size(360, 800),
    Size(800, 360),
    Size(800, 1280),
    Size(1280, 800),
  ]) {
    for (final scale in [1.0, 1.5, 2.0]) {
      testWidgets('H2 setup selesai ${size.width}x${size.height} skala $scale', (
        tester,
      ) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final navigated = <String>[];
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: SetupCompleteScreen(onNavigate: navigated.add),
          ),
        );
        await tester.pump(const Duration(seconds: 3));

        expect(find.text('Sistem siap dipakai'), findsOneWidget);
        final cta = find.widgetWithText(
          ElevatedButton,
          'Lanjut ke Ringkasan Usaha',
        );
        expect(cta, findsOneWidget);
        final ctaSize = tester.getSize(cta);
        expect(ctaSize.width, greaterThanOrEqualTo(48));
        expect(ctaSize.height, greaterThanOrEqualTo(48));
        expect(tester.takeException(), isNull);
        expect(navigated, ['/home']);
      });
    }
  }
}