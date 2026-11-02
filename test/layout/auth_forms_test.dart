import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:etoong/screens/auth/login_screen.dart';
import 'package:etoong/screens/auth/register_screen.dart';

const _tablet = Size(1280, 800);
const _phone = Size(390, 844);

Widget _buildScreen(Widget child, Size size) {
  return ProviderScope(
    child: MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(size: size),
        child: SizedBox(
          width: double.infinity,
          height: double.infinity,
          child: child,
        ),
      ),
    ),
  );
}

void main() {
  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('LoginScreen Tests', () {
    testWidgets('Renders LoginScreen on Phone', (tester) async {
      tester.view.physicalSize = _phone;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(_buildScreen(const LoginScreen(), _phone));
      await tester.pumpAndSettle();

      expect(find.text('Masuk ke Akun'), findsOneWidget);
      expect(find.text('Email'), findsOneWidget);
      expect(find.text('Kata Sandi'), findsOneWidget);
      expect(find.text('Ingat Saya'), findsOneWidget);
      expect(find.text('Lupa kata sandi?'), findsOneWidget);
      expect(find.text('Masuk'), findsOneWidget);
    });

    testWidgets('Renders LoginScreen on Tablet', (tester) async {
      tester.view.physicalSize = _tablet;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(_buildScreen(const LoginScreen(), _tablet));
      await tester.pumpAndSettle();

      expect(find.text('Masuk ke Akun'), findsOneWidget);
      expect(find.text('Etoong'), findsOneWidget);
      expect(find.text('Masuk'), findsOneWidget);
    });
  });

  group('RegisterScreen Tests', () {
    testWidgets('Renders RegisterScreen on Phone', (tester) async {
      tester.view.physicalSize = _phone;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(_buildScreen(const RegisterScreen(), _phone));
      await tester.pumpAndSettle();

      expect(find.text('Daftar Akun'), findsOneWidget);
      expect(find.text('Email'), findsOneWidget);
      expect(find.text('Daftar'), findsOneWidget);
      expect(find.text('Nama Lengkap'), findsOneWidget);
      expect(find.text('Nama Lengkap / Usaha'), findsNothing);
      expect(find.byType(TextFormField), findsNWidgets(4));
      final checkbox = tester.widget<Checkbox>(find.byType(Checkbox));
      expect(checkbox.value, isFalse);
    });

    testWidgets('Renders RegisterScreen on Tablet', (tester) async {
      tester.view.physicalSize = _tablet;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(_buildScreen(const RegisterScreen(), _tablet));
      await tester.pumpAndSettle();

      expect(find.text('Daftar Akun'), findsOneWidget);
      expect(find.textContaining('Satu aplikasi untuk'), findsOneWidget);
      expect(find.text('Daftar'), findsOneWidget);
    });

    testWidgets('Rejects short and mismatched passwords inline', (
      tester,
    ) async {
      tester.view.physicalSize = _phone;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(_buildScreen(const RegisterScreen(), _phone));
      await tester.enterText(find.byType(TextFormField).at(0), 'Budi');
      await tester.enterText(
        find.byType(TextFormField).at(1),
        'budi@example.com',
      );
      await tester.enterText(find.byType(TextFormField).at(2), '1234567');
      await tester.enterText(find.byType(TextFormField).at(3), 'different');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Daftar'));
      await tester.pump();

      expect(find.text('Kata sandi minimal 8 karakter'), findsOneWidget);
      expect(find.text('Konfirmasi kata sandi tidak sama'), findsOneWidget);
    });
  });
}
