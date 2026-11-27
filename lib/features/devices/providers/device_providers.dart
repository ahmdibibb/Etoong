import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers/auth_epoch_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../../utils/app_logger.dart';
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
  } catch (error) {
    AppLogger.warning(
      'deviceToken unavailable (${error.runtimeType})',
      tag: 'Startup',
    );
    return null;
  }
});

final currentDeviceIdProvider = FutureProvider<String?>((ref) async {
  if (await ref.watch(deviceTokenProvider.future) == null) return null;
  return ref.watch(deviceStorageProvider).readDeviceId();
});

final deviceRosterProvider = FutureProvider<DeviceRoster>((ref) async {
  ref.watch(authEpochProvider);
  final token = await ref.watch(deviceTokenProvider.future);
  if (token == null) throw const DeviceApiException(401);
  return ref.watch(deviceServiceProvider).fetchRoster(token);
});

final registeredDevicesProvider = FutureProvider<List<RegisteredDevice>>((
  ref,
) async {
  ref.watch(authEpochProvider);
  ref.watch(settingsProvider.select((settings) => settings.storeId));
  return ref.watch(deviceServiceProvider).listDevices();
});

final pairingCodesProvider = FutureProvider.autoDispose
    .family<List<PairingCode>, String>((ref, storeId) {
      ref.watch(authEpochProvider);
      return ref.watch(deviceServiceProvider).listPairingCodes(storeId);
    }, retry: (_, _) => null);
