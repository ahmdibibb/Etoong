import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/auth_service.dart';
import '../models/profile.dart';
import 'product_provider.dart';
import 'transaction_provider.dart';

// Auth Service Provider
final authServiceProvider = Provider<AuthService>((ref) => AuthService());

// Auth State Provider
final authStateProvider = StreamProvider<AuthState>((ref) {
  return ref.watch(authServiceProvider).authStateChanges;
});

// Current User Provider
final currentUserProvider = Provider<User?>((ref) {
  return ref.watch(authServiceProvider).currentUser;
});

// Profile Provider
final profileProvider = FutureProvider<Profile?>((ref) async {
  final authService = ref.watch(authServiceProvider);
  final profileData = await authService.getProfile();
  if (profileData == null) return null;
  return Profile.fromJson(profileData);
});

// Auth Actions Provider
class AuthNotifier extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncValue.data(null);

  /// Invalidate all cached data providers so fresh data loads
  void _invalidateAllData() {
    ref.invalidate(profileProvider);
    ref.invalidate(productsProvider);
    ref.invalidate(productCountProvider);
    ref.invalidate(todayStatsProvider);
    ref.invalidate(recentTransactionsProvider);
    ref.invalidate(todayTransactionsProvider);
    ref.invalidate(dailySalesProvider);
    ref.invalidate(filteredTransactionsProvider);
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
      return null; // Return null on success
    } catch (e, st) {
      String errorMessage = e.toString();
      if (e is AuthException) {
        errorMessage = e.message;
      }
      return errorMessage;
    }
  }

  Future<void> signOut() async {
    final authService = ref.read(authServiceProvider);
    await authService.signOut();
    _invalidateAllData();
    state = const AsyncValue.data(null);
  }
}

final authNotifierProvider =
    NotifierProvider<AuthNotifier, AsyncValue<void>>(AuthNotifier.new);

