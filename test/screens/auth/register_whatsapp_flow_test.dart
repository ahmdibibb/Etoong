import 'dart:convert';

import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/screens/auth/register_screen.dart';
import 'package:etoong/services/auth_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  testWidgets(
    'Daftar memerlukan nomor valid dan persetujuan sebelum mengirim metadata',
    (tester) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final requests = <Map<String, dynamic>>[];
      final gotrue = GoTrueClient(
        url: 'https://example.supabase.co/auth/v1',
        autoRefreshToken: false,
        flowType: AuthFlowType.implicit,
        httpClient: MockClient((request) async {
          requests.add(jsonDecode(request.body) as Map<String, dynamic>);
          if (requests.length == 1) {
            return Response(
              '{"code":"unexpected_failure","msg":"Galat internal Auth"}',
              400,
              headers: {'content-type': 'application/json'},
            );
          }
          return Response(
            '{"id":"owner","email":"owner@example.test","app_metadata":{},"user_metadata":{},"created_at":"2026-12-04T00:00:00Z"}',
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      addTearDown(gotrue.dispose);
      final router = GoRouter(
        initialLocation: '/register',
        routes: [
          GoRoute(path: '/register', builder: (_, _) => const RegisterScreen()),
          GoRoute(
            path: '/onboarding',
            builder: (_, _) => const Scaffold(body: Text('Selamat datang')),
          ),
          GoRoute(
            path: '/login',
            builder: (_, _) => const Scaffold(body: Text('Masuk ke Akun')),
          ),
          GoRoute(
            path: '/verify-email',
            builder: (_, state) => Scaffold(
              body: Text('Verifikasi ${state.uri.queryParameters['email']}'),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authServiceProvider.overrideWithValue(AuthService(auth: gotrue)),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();
      expect(find.text('Selamat datang'), findsOneWidget);
      router.go('/register');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Masuk'));
      await tester.pumpAndSettle();
      expect(find.text('Masuk ke Akun'), findsOneWidget);
      router.go('/register');
      await tester.pumpAndSettle();

      final fields = find.byType(TextFormField);
      expect(
        tester.widget<TextField>(find.byType(TextField).at(1)).keyboardType,
        TextInputType.phone,
      );
      await tester.enterText(fields.at(0), 'owner@example.test');
      await tester.enterText(fields.at(2), 'password123');
      await tester.enterText(fields.at(3), 'password123');

      final showPassword = find.byTooltip('Tampilkan kata sandi');
      await tester.ensureVisible(showPassword);
      await tester.tap(showPassword);
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField).at(2)).obscureText,
        isFalse,
      );
      final showConfirmation = find.byTooltip(
        'Tampilkan konfirmasi kata sandi',
      );
      await tester.ensureVisible(showConfirmation);
      await tester.tap(showConfirmation);
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField).at(3)).obscureText,
        isFalse,
      );

      Future<void> submit() async {
        await tester.ensureVisible(find.text('Daftar'));
        await tester.tap(find.text('Daftar'));
        await tester.pumpAndSettle();
      }

      await submit();
      expect(find.text('Nomor WhatsApp wajib diisi.'), findsOneWidget);
      for (final invalid in [
        '07123456789',
        '0812',
        '0812345678901234',
        '0812ABC5678',
      ]) {
        await tester.enterText(fields.at(1), invalid);
        await submit();
        expect(find.textContaining('Masukkan 10–15 digit'), findsOneWidget);
      }
      await tester.enterText(fields.at(1), '+62 812-3456-7890');
      await submit();
      expect(
        find.text('Centang persetujuan syarat dan kebijakan untuk mendaftar.'),
        findsOneWidget,
      );
      expect(requests, isEmpty);
      Future<void> dismissSnackBars() async {
        tester
            .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger))
            .clearSnackBars();
        await tester.pumpAndSettle();
      }

      await dismissSnackBars();
      final consentText = find.text(
        'Dengan ini saya menyatakan telah membaca & menyetujui Ketentuan Layanan dan Kebijakan Privasi Etoong.',
      );
      await tester.ensureVisible(consentText);
      await tester.tap(consentText);
      await tester.pumpAndSettle();
      await submit();
      expect(requests, hasLength(1));
      expect(requests.single['data'], {'whatsapp': '+6281234567890'});
      expect(find.text('Pendaftaran gagal. Coba lagi.'), findsOneWidget);
      expect(find.text('Galat internal Auth'), findsNothing);
      await dismissSnackBars();
      await submit();
      expect(requests, hasLength(2));
      expect(requests.last['data'], {'whatsapp': '+6281234567890'});
      expect(find.text('Verifikasi owner@example.test'), findsOneWidget);
    },
  );
}
