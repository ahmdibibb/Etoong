import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/devices/screens/device_pairing_code_entry_screen.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/screens/auth/verify_email_screen.dart';
import 'package:etoong/services/auth_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:etoong/screens/auth/login_screen.dart';
import 'package:etoong/screens/auth/register_screen.dart';

const _tablet = Size(1280, 800);
const _phone = Size(390, 844);

class _LimitedAuth extends AuthService {
  @override
  Future<AuthResponse> signUp({
    required String email,
    required String password,
    required String whatsapp,
  }) async =>
      throw const AuthException('opaque', code: 'over_email_send_rate_limit');

  @override
  Future<void> resendConfirmation(String email) async =>
      throw const AuthException('opaque', code: 'over_request_rate_limit');
}

Widget _buildScreen(
  Widget child,
  Size size, {
  double scale = 1.0,
  AuthService? auth,
}) {
  return ProviderScope(
    overrides: [if (auth != null) authServiceProvider.overrideWithValue(auth)],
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
    for (final size in [const Size(360, 800), const Size(1024, 720), _tablet]) {
      for (final scale in [1.0, 1.5, 2.0]) {
        testWidgets('Masuk membuka kode pasang $size × $scale', (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final router = GoRouter(
            initialLocation: '/login',
            routes: [
              GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
              GoRoute(
                path: '/device-pair',
                builder: (_, _) => const DevicePairingCodeEntryScreen(),
              ),
            ],
          );
          addTearDown(router.dispose);
          await tester.pumpWidget(
            ProviderScope(
              overrides: [deviceTokenProvider.overrideWith((_) async => null)],
              child: MaterialApp.router(
                routerConfig: router,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final pairing = find.widgetWithText(TextButton, 'Punya kode pasang?');
          expect(pairing, findsOneWidget);
          await tester.ensureVisible(pairing);
          await tester.pumpAndSettle();
          expect(
            tester.getSize(pairing).shortestSide,
            greaterThanOrEqualTo(48),
          );
          expect(pairing.hitTestable(), findsOneWidget);
          await tester.tap(pairing);
          await tester.pumpAndSettle();
          final destination = find.byType(DevicePairingCodeEntryScreen);
          expect(destination, findsOneWidget);
          expect(
            GoRouterState.of(tester.element(destination)).uri.path,
            '/device-pair',
          );
          expect(tester.takeException(), isNull);
        });
      }
    }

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

  for (final size in [const Size(360, 800), const Size(1024, 720), _tablet]) {
    for (final scale in [1.0, 1.5, 2.0]) {
      testWidgets('Pesan batas Auth terbaca $size × $scale', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final auth = _LimitedAuth();
        await tester.pumpWidget(
          _buildScreen(const RegisterScreen(), size, scale: scale, auth: auth),
        );
        final fields = find.byType(TextFormField);
        for (final (index, value) in [
          'pemilik@example.test',
          '081234567890',
          'password123',
          'password123',
        ].indexed) {
          await tester.ensureVisible(fields.at(index));
          await tester.enterText(fields.at(index), value);
        }
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        final consent = find.byType(Checkbox);
        await tester.ensureVisible(consent);
        await tester.pumpAndSettle();
        await tester.tap(consent);
        final register = find.widgetWithText(ElevatedButton, 'Daftar');
        await tester.ensureVisible(register);
        await tester.pumpAndSettle();
        await tester.tap(register);
        await tester.pumpAndSettle();
        expect(
          find
              .textContaining('Batas pengiriman email konfirmasi')
              .hitTestable(),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        tester
            .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger))
            .removeCurrentSnackBar();
        await tester.pumpAndSettle();
        await tester.pumpWidget(
          _buildScreen(
            const VerifyEmailScreen(email: 'pemilik@example.test'),
            size,
            scale: scale,
            auth: auth,
          ),
        );
        await tester.pumpAndSettle();
        final resend = find.widgetWithText(
          ElevatedButton,
          'Kirim ulang tautan',
        );
        await tester.ensureVisible(resend);
        await tester.pumpAndSettle();
        expect(tester.getSize(resend).shortestSide, greaterThanOrEqualTo(48));
        await tester.tap(resend);
        await tester.pumpAndSettle();
        final error = find.textContaining(
          'Terlalu banyak percobaan dari jaringan ini.',
        );
        await tester.ensureVisible(error);
        await tester.pumpAndSettle();
        expect(error.hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
