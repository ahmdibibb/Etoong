import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../features/devices/providers/device_connect_provider.dart';
import '../features/devices/providers/device_providers.dart';
import '../utils/app_error_message.dart';
import '../services/auth_service.dart';
import '../models/profile.dart';
import 'auth_epoch_provider.dart';

// Auth Service Provider
final authServiceProvider = Provider<AuthService>((ref) => AuthService());

// Auth State Provider
final authStateProvider = StreamProvider<AuthState>((ref) {
  return ref.watch(authServiceProvider).authStateChanges;
});

/// Reactive session user. Recomputes on every auth event, then reads the
/// live client so login/logout/token refresh stay in sync.
final currentUserProvider = Provider<User?>((ref) {
  ref.watch(authStateProvider);
  return SupabaseConfig.client.auth.currentUser;
});

/// Stable user id — same string across token refresh, so cart/settings
/// only reset when the account actually changes.
final currentUserIdProvider = Provider<String?>((ref) {
  return ref.watch(currentUserProvider)?.id;
});

// Profile Provider
final profileProvider = FutureProvider<Profile?>((ref) async {
  final userId = ref.watch(currentUserIdProvider);
  if (userId == null) return null;
  final authService = ref.watch(authServiceProvider);
  final profileData = await authService.getProfile();
  if (profileData == null) return null;
  return Profile.fromJson(profileData);
});

// Auth Actions Provider
class AuthNotifier extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncValue.data(null);

  /// Naikkan generasi akun: seluruh provider yang menyimpan data akun
  /// (produk, transaksi, laporan, pengaturan, keranjang, dll.) otomatis
  /// dibuang cache-nya dan dimuat ulang untuk sesi yang baru.
  void _bumpAuthEpoch() => ref.read(authEpochProvider.notifier).bump();

  Future<bool> signIn(String email, String password) async {
    state = const AsyncValue.loading();
    try {
      final authService = ref.read(authServiceProvider);
      final response = await authService.signIn(
        email: email.trim(),
        password: password,
      );
      if (response.user?.emailConfirmedAt == null) {
        await authService.signOut();
        throw const AuthException(
          'Email belum diverifikasi. Periksa kotak masuk Anda.',
        );
      }
      state = const AsyncValue.data(null);
      // Masuk dengan email pada perangkat yang belum terdaftar menawarkan
      // sambung otomatis. Perangkat bertoken atau status yang gagal dibaca
      // tidak boleh ditawari, agar sambung tidak menimpa pasangan lama.
      final connect = ref.read(deviceConnectProvider.notifier);
      try {
        final hasDevice = await ref.read(deviceTokenProvider.future) != null;
        if (hasDevice) {
          connect.clear();
        } else {
          connect.start(setup: false);
        }
      } catch (_) {
        connect.clear();
      }
      _bumpAuthEpoch();
      return true;
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      return false;
    }
  }

  Future<String?> signUp({
    required String email,
    required String password,
    required String whatsapp,
  }) async {
    state = const AsyncValue.loading();
    try {
      final authService = ref.read(authServiceProvider);
      final response = await authService.signUp(
        email: email.trim(),
        password: password,
        whatsapp: whatsapp,
      );
      // Registration and login remain separate steps. This also prevents a
      // backend with confirmation accidentally disabled from opening private
      // routes immediately after sign-up.
      if (response.session != null) await authService.signOut();
      state = const AsyncValue.data(null);
      return null;
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      if (e is AuthException) {
        final rateLimit = _confirmationRateLimitMessage(e);
        if (rateLimit != null) return rateLimit;
        if (!isNetworkError(e)) {
          return switch (e.code) {
            'invalid_whatsapp' => 'Masukkan nomor WhatsApp yang valid.',
            'weak_password' => 'Gunakan kata sandi yang lebih kuat.',
            'email_address_invalid' => 'Periksa kembali alamat email Anda.',
            _ => 'Pendaftaran gagal. Coba lagi.',
          };
        }
      }
      return userMessage(e, fallback: 'Pendaftaran gagal. Coba lagi.');
    }
  }

  Future<String?> resendConfirmation(String email) async {
    state = const AsyncValue.loading();
    try {
      await ref.read(authServiceProvider).resendConfirmation(email.trim());
      state = const AsyncValue.data(null);
      return null;
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      return (e is AuthException ? _confirmationRateLimitMessage(e) : null) ??
          'Tidak dapat mengirim tautan. Periksa koneksi lalu coba lagi.';
    }
  }

  Future<void> signOut() async {
    final authService = ref.read(authServiceProvider);
    ref.read(deviceConnectProvider.notifier).clear();
    await authService.signOut();
    _bumpAuthEpoch();
    state = const AsyncValue.data(null);
  }
}

final authNotifierProvider = NotifierProvider<AuthNotifier, AsyncValue<void>>(
  AuthNotifier.new,
);

String? _confirmationRateLimitMessage(
  AuthException error,
) => switch (error.code) {
  'over_email_send_rate_limit' =>
    'Batas pengiriman email konfirmasi sedang tercapai. Coba lagi dalam sekitar 1 jam.',
  'over_request_rate_limit' =>
    'Terlalu banyak percobaan dari jaringan ini. Tunggu beberapa menit lalu coba lagi.',
  _ => null,
};
