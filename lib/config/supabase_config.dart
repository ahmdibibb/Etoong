import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseConfig {
  /// Supabase project URL — injected via --dart-define at build time.
  /// NEVER hardcode credentials in source code.
  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');

  /// Supabase publishable (anon) key — injected via --dart-define at build time.
  static const String supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  /// Validates that environment variables are provided, then initializes Supabase.
  static Future<void> initialize() async {
    if (supabaseUrl.isEmpty || supabaseAnonKey.isEmpty) {
      throw StateError(
        'Supabase credentials tidak di-set!\n'
        'Jalankan dengan:\n'
        '  flutter run \\\n'
        '    --dart-define=SUPABASE_URL=https://xxx.supabase.co \\\n'
        '    --dart-define=SUPABASE_ANON_KEY=your-anon-key\n'
        'Atau gunakan file .vscode/launch.json / .env untuk development.',
      );
    }

    await Supabase.initialize(
      url: supabaseUrl,
      publishableKey: supabaseAnonKey,
    );
  }

  static SupabaseClient get client => Supabase.instance.client;
}
