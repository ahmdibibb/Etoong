import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseConfig {
  /// Supabase project URL — injected via --dart-define or fallback to project default.
  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://okuvxjxstvafytlpczpe.supabase.co',
  );

  /// Supabase publishable (anon) key — injected via --dart-define or fallback to project default.
  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue:
        'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Im9rdXZ4anhzdHZhZnl0bHBjenBlIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzE3MDA4MTcsImV4cCI6MjA4NzI3NjgxN30.ZwTwgkV_bfXD5rbmhCCNoX2hL9o5WNGDXxgvOgfe6B4',
  );

  /// Validates that environment variables are provided, then initializes Supabase.
  static Future<void> initialize() async {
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
    );
  }

  static SupabaseClient get client => Supabase.instance.client;
}
