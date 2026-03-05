import 'package:supabase_flutter/supabase_flutter.dart';

void main() async {
  print('Initializing Supabase...');
  await Supabase.initialize(
    url: 'https://fxytkkgbxurqxwgqhewm.supabase.co',
    anonKey: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImZ4eXRra2dieHVycXh3Z3FoZXdtIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzE2OTk4NDUsImV4cCI6MjA4NzI3NTg0NX0._daDyqkOkbr6qDC_yIms9Y2YFhmKUpFBrf5dLRQIV7g',
  );

  final client = Supabase.instance.client;
  
  try {
    print('Attempting to sign up test user...');
    final res = await client.auth.signUp(
      email: 'test_kopras_${DateTime.now().millisecondsSinceEpoch}@example.com',
      password: 'password123',
      data: {'full_name': 'Test User'},
    );
    print('Sign up success! User ID: ${res.user?.id}');
  } on AuthException catch (e) {
    print('Auth Exception: ${e.message}');
  } catch (e) {
    print('Unknown Exception: $e');
  }
}
