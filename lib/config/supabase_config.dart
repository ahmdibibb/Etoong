import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseConfig {
  // TODO: Ganti dengan URL dan Anon Key dari project Supabase Anda
  static const String supabaseUrl = 'https://okuvxjxstvafytlpczpe.supabase.co';
  static const String supabaseAnonKey = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Im9rdXZ4anhzdHZhZnl0bHBjenBlIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzE3MDA4MTcsImV4cCI6MjA4NzI3NjgxN30.ZwTwgkV_bfXD5rbmhCCNoX2hL9o5WNGDXxgvOgfe6B4';

  static Future<void> initialize() async {
    await Supabase.initialize(
      url: supabaseUrl,
      anonKey: supabaseAnonKey,
    );
  }

  static SupabaseClient get client => Supabase.instance.client;
}
