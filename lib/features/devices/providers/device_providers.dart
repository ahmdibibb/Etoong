import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers/auth_epoch_provider.dart';
import '../../../providers/settings_provider.dart';
import '../models/device_models.dart';
import '../services/device_service.dart';
import '../services/device_storage.dart';

final deviceStorageProvider = Provider<DeviceStorage>((ref) => DeviceStorage());

final deviceServiceProvider = Provider<DeviceService>(
  (ref) => DeviceService(storage: ref.watch(deviceStorageProvider)),
);

/// Token perangkat tersimpan, atau `null` bila perangkat belum terdaftar.
final deviceTokenProvider = FutureProvider<String?>((ref) async {
  final storage = ref.watch(deviceStorageProvider);
  try {
    await storage.ensureInstalled();
    return await storage.readToken();
  } catch (_) {
    // A failed reinstall cleanup must not expose a persisted Keychain token.
    return null;
  }
});

final deviceEmployeesProvider = FutureProvider<List<DeviceEmployee>>((
  ref,
) async {
  final token = await ref.watch(deviceTokenProvider.future);
  if (token == null) throw const DeviceApiException(401);
  return ref.watch(deviceServiceProvider).fetchEmployees(token);
});

final registeredDevicesProvider = FutureProvider<List<RegisteredDevice>>((
  ref,
) async {
  ref.watch(authEpochProvider);
  ref.watch(settingsProvider.select((settings) => settings.storeId));
  return ref.watch(deviceServiceProvider).listDevices();
});

// GoTrue announces the session before the device binding RPC finishes.
class DeviceBinding extends Notifier<bool> {
  @override
  bool build() => false;

  Future<void> complete(String token, DeviceLoginResult result) async {
    state = true;
    try {
      await ref.read(deviceServiceProvider).completeLogin(token, result);
      ref.read(authEpochProvider.notifier).bump();
    } finally {
      state = false;
    }
  }
}

final deviceBindingProvider = NotifierProvider<DeviceBinding, bool>(
  DeviceBinding.new,
);
