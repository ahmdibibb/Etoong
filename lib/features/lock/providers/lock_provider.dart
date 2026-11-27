import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../providers/auth_epoch_provider.dart';
import '../../../providers/auth_provider.dart';
import '../../../utils/startup_timeout.dart';
import '../../devices/providers/device_providers.dart';

final restoredDeviceSessionProvider = FutureProvider<bool>((ref) async {
  final auth = ref.listen(authStateProvider.future, (_, _) {});
  final AuthState first;
  try {
    first = await withStartupTimeout(
      'restoredDeviceSession.firstAuthEvent',
      auth.read(),
    );
  } finally {
    auth.close();
  }
  // Pemulihan Supabase bisa selesai menyegarkan token sebelum widget pertama.
  final restored =
      first.event == AuthChangeEvent.initialSession ||
      first.event == AuthChangeEvent.tokenRefreshed;
  if (!restored || first.session == null) {
    return false;
  }
  final token = ref.listen(deviceTokenProvider.future, (_, _) {});
  try {
    return await withStartupTimeout('deviceToken', token.read()) != null;
  } finally {
    token.close();
  }
}, retry: (_, _) => null);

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
