import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:etoong/features/business_onboarding/screens/setup_complete_screen.dart';
import 'package:etoong/screens/auth/verify_email_screen.dart';

const _viewports = <Size>[
  Size(360, 800),
  Size(390, 844),
  Size(430, 932),
  Size(600, 960),
  Size(800, 1280),
  Size(1280, 800),
];

Widget _app(Widget child, Size size, {double textScale = 1}) {
  return ProviderScope(
    child: MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
        ),
        child: child,
      ),
    ),
  );
}

void main() {
  for (final size in _viewports) {
    testWidgets('email verification fits ${size.width}x${size.height}', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        _app(const VerifyEmailScreen(email: 'pemilik@example.com'), size),
      );
      await tester.pump();
      expect(find.text('Periksa email Anda'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('setup complete fits ${size.width}x${size.height}', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        _app(SetupCompleteScreen(onNavigate: (_) {}), size),
      );
      await tester.pump();
      expect(find.text('Sistem siap dipakai'), findsOneWidget);
      await tester.pump(SetupCompleteScreen.autoRedirect);
      expect(tester.takeException(), isNull);
    });
  }

  for (final scale in [1.3, 1.6]) {
    testWidgets('verification remains scrollable at text scale $scale', (
      tester,
    ) async {
      const size = Size(360, 800);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        _app(
          const VerifyEmailScreen(email: 'pemilik@example.com'),
          size,
          textScale: scale,
        ),
      );
      await tester.pump();
      expect(find.byType(SingleChildScrollView), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
