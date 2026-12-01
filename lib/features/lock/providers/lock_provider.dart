import 'dart:convert';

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
  final token = ref.listen(deviceTokenOrNullProvider, (_, _) {});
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

final deviceSessionEndedProvider =
    NotifierProvider<DeviceSessionEndedNotifier, bool>(
      DeviceSessionEndedNotifier.new,
    );

class DeviceSessionEndedNotifier extends Notifier<bool> {
  @override
  bool build() {
    ref.watch(authEpochProvider);
    return false;
  }

  void lock() {
    state = true;
    ref.read(lockProvider.notifier).lock();
  }
}

Future<void> lockRevokedDeviceSession(
  ProviderContainer container, {
  required String accessToken,
  required String? Function() readCurrentAccessToken,
}) async {
  if (await container.read(deviceTokenOrNullProvider) == null) return;
  final currentAccessToken = readCurrentAccessToken();
  if (currentAccessToken == null) return;
  if (accessToken != currentAccessToken) {
    final id = _sessionId(accessToken);
    if (id == null || id != _sessionId(currentAccessToken)) return;
  }
  container.read(deviceSessionEndedProvider.notifier).lock();
}

String? _sessionId(String token) {
  final parts = token.split('.');
  if (parts.length != 3) return null;
  try {
    final payload = jsonDecode(utf8.decode(base64Url.decode(parts[1])));
    return switch (payload) {
      {'session_id': final String id} => id,
      _ => null,
    };
  } on FormatException {
    return null;
  }
}
