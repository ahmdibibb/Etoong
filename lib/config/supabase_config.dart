import 'dart:async';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'device_session_http_client.dart';

class SupabaseConfig {
  /// Supabase project URL — wajib di-set lewat `--dart-define-from-file=.env`.
  ///
  /// Tidak ada fallback di kode: kredensial tidak boleh ikut ter-commit.
  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');

  /// Supabase publishable (anon) key — wajib dari `.env` (lihat `.env.example`).
  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
  );

  /// Validates that environment variables are provided, then initializes Supabase.
  static Future<void> initialize({
    required FutureOr<void> Function(String accessToken) onRevokedSession,
  }) async {
    if (supabaseUrl.isEmpty || supabaseAnonKey.isEmpty) {
      throw StateError(
        'Supabase credentials tidak di-set!\n'
        'Jalankan dengan:\n'
        '  flutter run --dart-define-from-file=.env\n'
        'Salin .env.example menjadi .env (jangan di-commit).',
      );
    }

    await Supabase.initialize(
      url: supabaseUrl,
      publishableKey: supabaseAnonKey,
      httpClient: DeviceSessionHttpClient(
        http.Client(),
        onRevokedSession: onRevokedSession,
      ),
    );
  }

  static SupabaseClient get client => Supabase.instance.client;
}
