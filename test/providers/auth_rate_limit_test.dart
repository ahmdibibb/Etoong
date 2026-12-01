import 'dart:convert';

import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/services/auth_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  const messages = {
    'over_email_send_rate_limit':
        'Batas pengiriman email konfirmasi sedang tercapai. Coba lagi dalam sekitar 1 jam.',
    'over_request_rate_limit':
        'Terlalu banyak percobaan dari jaringan ini. Tunggu beberapa menit lalu coba lagi.',
  };
  for (final code in [...messages.keys, 'unexpected_failure']) {
    for (final resend in [false, true]) {
      test('${resend ? 'resendConfirmation' : 'signUp'}: $code', () async {
        final auth = GoTrueClient(
          url: 'https://example.test/auth/v1',
          autoRefreshToken: false,
          flowType: AuthFlowType.implicit,
          httpClient: MockClient(
            (_) async => Response(
              jsonEncode({'code': code, 'msg': 'Detail internal Auth'}),
              429,
              headers: {'x-supabase-api-version': '2024-01-01'},
            ),
          ),
        );
        addTearDown(auth.dispose);
        final container = ProviderContainer(
          overrides: [
            authServiceProvider.overrideWithValue(AuthService(auth: auth)),
          ],
        );
        addTearDown(container.dispose);
        final notifier = container.read(authNotifierProvider.notifier);
        final message = resend
            ? await notifier.resendConfirmation('owner@example.test')
            : await notifier.signUp(
                email: 'owner@example.test',
                password: 'password123',
                whatsapp: '081234567890',
              );
        expect(
          (container.read(authNotifierProvider).error as AuthException).code,
          code,
        );
        expect(
          message,
          messages[code] ??
              (resend
                  ? 'Tidak dapat mengirim tautan. Periksa koneksi lalu coba lagi.'
                  : 'Pendaftaran gagal. Coba lagi.'),
        );
      });
    }
  }
}
