import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:etoong/screens/auth/login_screen.dart';
import 'package:etoong/screens/auth/register_screen.dart';

const _tablet = Size(1280, 800);
const _phone = Size(390, 844);

Widget _buildScreen(Widget child, Size size, {double scale = 1.0}) {
  return ProviderScope(
    child: MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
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
      expect(find.text('Ingat Saya'), findsNothing);
      expect(find.text('Masuk dengan Biometrik'), findsNothing);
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
    for (final size in [const Size(360, 800), const Size(1024, 720)]) {
      for (final scale in [1.0, 1.5, 2.0]) {
        testWidgets('Form daftar $size, text scale $scale', (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(
            _buildScreen(const RegisterScreen(), size, scale: scale),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('Daftar Akun'), findsOneWidget);
          expect(find.text('Nama Lengkap'), findsNothing);
          if (size.width > size.height) {
            expect(find.textContaining('Satu aplikasi untuk'), findsOneWidget);
          }
          final fields = [
            'Email',
            'Nomor WhatsApp',
            'Kata Sandi',
            'Konfirmasi Kata Sandi',
          ];
          final positions = fields
              .map((label) => tester.getTopLeft(find.text(label)).dy)
              .toList();
          expect(positions, [...positions]..sort());
          expect(find.text('Daftar'), findsOneWidget);
          for (final finder in [
            find.byType(TextFormField),
            find.byType(IconButton),
            find.byType(Checkbox),
            find.bySubtype<ButtonStyleButton>(),
          ]) {
            for (final element in finder.evaluate()) {
              final target = (element.renderObject! as RenderBox).size;
              expect(target.width, greaterThanOrEqualTo(48));
              expect(target.height, greaterThanOrEqualTo(48));
            }
          }

          await tester.ensureVisible(find.text('Daftar'));
          await tester.tap(find.text('Daftar'));
          await tester.pumpAndSettle();
          expect(find.text('Nomor WhatsApp wajib diisi.'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
