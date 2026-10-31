import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:etoong/screens/auth/onboarding_screen.dart';

const _tablet = Size(1280, 800);
const _phone = Size(390, 844);

Widget _buildScreen(Size size) {
  return MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(size: size),
      child: const SizedBox(
        width: double.infinity,
        height: double.infinity,
        child: OnboardingScreen(),
      ),
    ),
  );
}

void main() {
  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('Renders phone onboarding with phone texts and buttons', (tester) async {
    tester.view.physicalSize = _phone;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(_buildScreen(_phone));
    await tester.pumpAndSettle();

    expect(find.textContaining('Kelola Bisnis'), findsOneWidget);
    expect(find.text('Daftar Akun'), findsOneWidget);
    expect(find.text('Masuk'), findsOneWidget);
  });

  testWidgets('Renders tablet onboarding with tablet split layout and buttons', (tester) async {
    tester.view.physicalSize = _tablet;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(_buildScreen(_tablet));
    await tester.pumpAndSettle();

    expect(find.textContaining('Menganalisa Perilaku'), findsOneWidget);
    expect(find.text('Etoong'), findsOneWidget);
    expect(find.text('Daftar'), findsOneWidget);
    expect(find.text('Masuk'), findsOneWidget);
  });
}

