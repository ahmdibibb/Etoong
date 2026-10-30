import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../services/auth_service.dart';
import '../models/profile.dart';
import 'product_provider.dart';
import 'transaction_provider.dart';
import 'report_provider.dart';
import '../features/rekap_kas/providers/rekap_kas_providers.dart';
import '../features/attendance/providers/attendance_providers.dart';
import 'saved_order_provider.dart';
import 'settings_provider.dart';
import 'cart_provider.dart';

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

  /// Invalidate all cached data providers so fresh data loads.
  // PENTING: Update list ini setiap kali menambah provider baru yang harus di-reset saat login/logout.
  void _invalidateAllData() {
    ref.invalidate(profileProvider);
    ref.invalidate(productsProvider);
    ref.invalidate(productCountProvider);
    ref.invalidate(todayStatsProvider);
    ref.invalidate(recentTransactionsProvider);
    ref.invalidate(dailySalesProvider);
    ref.invalidate(filteredTransactionsProvider);
    ref.invalidate(reportDataProvider);
    ref.invalidate(expenseCategoriesProvider);
    ref.invalidate(recentSummariesProvider);
    ref.invalidate(dailySummaryProvider);
    ref.invalidate(allEmployeesProvider);
    ref.invalidate(activeEmployeesProvider);
    ref.invalidate(savedOrdersProvider);
    ref.invalidate(activeSavedOrderIdProvider);
    ref.invalidate(activeSavedOrderNameProvider);
    ref.invalidate(settingsProvider);
    ref.invalidate(cartProvider);
  }

  Future<bool> signIn(String email, String password) async {
    state = const AsyncValue.loading();
    try {
      final authService = ref.read(authServiceProvider);
      await authService.signIn(email: email, password: password);
      state = const AsyncValue.data(null);
      _invalidateAllData();
      return true;
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      return false;
    }
  }

  Future<String?> signUp(String email, String password, String fullName) async {
    state = const AsyncValue.loading();
    try {
      final authService = ref.read(authServiceProvider);
      await authService.signUp(
        email: email,
        password: password,
        fullName: fullName,
      );
      state = const AsyncValue.data(null);
      _invalidateAllData();
      return null;
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      if (e is AuthException) return e.message;
      return e.toString();
    }
  }

  Future<void> signOut() async {
    final authService = ref.read(authServiceProvider);
    await authService.signOut();
    _invalidateAllData();
    state = const AsyncValue.data(null);
  }
}

final authNotifierProvider = NotifierProvider<AuthNotifier, AsyncValue<void>>(
  AuthNotifier.new,
);
