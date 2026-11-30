import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../config/supabase_tables.dart';
import '../utils/indonesian_phone.dart';

class AuthService {
  static const String authRedirectUrl = 'etoong://auth-callback';
  static const String passwordRecoveryRedirectUrl = 'etoong://reset-password';

  AuthService({GoTrueClient? auth, SupabaseClient? client})
    : _authOverride = auth,
      _clientOverride = client;

  final GoTrueClient? _authOverride;
  final SupabaseClient? _clientOverride;

  GoTrueClient get _auth => _authOverride ?? SupabaseConfig.client.auth;
  SupabaseClient get _client => _clientOverride ?? SupabaseConfig.client;

  // Get current user
  User? get currentUser => _auth.currentUser;

  // Listen to auth state changes
  Stream<AuthState> get authStateChanges => _auth.onAuthStateChange;

  // Sign up
  Future<AuthResponse> signUp({
    required String email,
    required String password,
    required String whatsapp,
  }) async {
    final number = stripPhoneSeparators(whatsapp);
    if (!isIndonesianPhone(number)) {
      throw const AuthException(
        'Nomor WhatsApp tidak valid.',
        code: 'invalid_whatsapp',
      );
    }
    return await _auth.signUp(
      email: email,
      password: password,
      data: {'whatsapp': number},
      emailRedirectTo: authRedirectUrl,
    );
  }

  Future<void> resendConfirmation(String email) async {
    await _auth.resend(
      type: OtpType.signup,
      email: email,
      emailRedirectTo: authRedirectUrl,
    );
  }

  Future<AuthResponse> refreshSession() => _auth.refreshSession();

  Future<void> sendPasswordReset(String email) {
    return _auth.resetPasswordForEmail(
      email,
      redirectTo: passwordRecoveryRedirectUrl,
    );
  }

  Future<void> updatePassword(String password) async {
    await _auth.updateUser(UserAttributes(password: password));
  }

  // Sign in
  Future<AuthResponse> signIn({
    required String email,
    required String password,
  }) async {
    return await _auth.signInWithPassword(email: email, password: password);
  }

  // Sign out
  Future<void> signOut() async {
    await _auth.signOut();
  }

  // Get profile
  Future<Map<String, dynamic>?> getProfile() async {
    final userId = currentUser?.id;
    if (userId == null) return null;

    final response = await _client
        .from(SupaTables.profiles)
        .select('id, full_name, email, store_id, created_at')
        .eq('id', userId)
        .maybeSingle();

    return response;
  }
}
