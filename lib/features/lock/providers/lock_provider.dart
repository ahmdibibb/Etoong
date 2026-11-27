import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../providers/auth_epoch_provider.dart';
import '../../../providers/auth_provider.dart';
import '../../devices/providers/device_providers.dart';

final restoredDeviceSessionProvider = FutureProvider<bool>((ref) async {
  final firstEvent = Completer<AuthState>();
  final authSubscription = ref.listen(authStateProvider, (_, next) {
    if (firstEvent.isCompleted || next.isLoading) return;
    if (next.hasError) {
      firstEvent.completeError(next.error!, next.stackTrace);
    } else if (next.hasValue) {
      firstEvent.complete(next.value!);
    }
  }, fireImmediately: true);
  final first = await firstEvent.future;
  authSubscription.close();
  // Pemulihan Supabase bisa selesai menyegarkan token sebelum widget pertama.
  final restored =
      first.event == AuthChangeEvent.initialSession ||
      first.event == AuthChangeEvent.tokenRefreshed;
  if (!restored || first.session == null) {
    return false;
  }
  final tokenRead = Completer<bool>();
  final tokenSubscription = ref.listen(deviceTokenProvider, (_, next) {
    if (tokenRead.isCompleted || next.isLoading) return;
    if (next.hasError) {
      tokenRead.completeError(next.error!, next.stackTrace);
    } else if (next.hasValue) {
      tokenRead.complete(next.value != null);
    }
  }, fireImmediately: true);
  final hasToken = await tokenRead.future;
  tokenSubscription.close();
  return hasToken;
});

/// Status gembok layar. Keranjang dan state lain tetap di provider masing-masing.
class LockNotifier extends Notifier<bool> {
  @override
  bool build() {
    ref.watch(authEpochProvider);
    return false;
  }

  void lock() => state = true;

  void unlock() => state = false;
}

final lockProvider = NotifierProvider<LockNotifier, bool>(LockNotifier.new);
