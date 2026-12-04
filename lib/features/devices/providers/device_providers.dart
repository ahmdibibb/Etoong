import 'dart:async';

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
    rethrow;
  }
}, retry: (_, _) => null);

final cashierModeProvider = Provider<bool?>((ref) {
  final token = ref.watch(deviceTokenProvider);
  if (token.isLoading || token.hasError) return null;
  return token.requireValue != null;
});

// Read AsyncValue so token errors don't cross GoRouter's guarded zone.
final deviceTokenOrNullProvider = Provider<Future<String?>>((ref) {
  final token = Completer<String?>();
  ref.listen(deviceTokenProvider, (_, next) {
    if (token.isCompleted) {
      ref.invalidateSelf();
    } else if (!next.isLoading) {
      token.complete(next.asData?.value);
    }
  }, fireImmediately: true);
  return token.future;
});

final currentDeviceIdProvider = FutureProvider<String?>((ref) async {
  if (await ref.watch(deviceTokenOrNullProvider) == null) {
    return null;
  }
  return ref.watch(deviceStorageProvider).readDeviceId();
});

final deviceRosterProvider = FutureProvider<DeviceRoster>((ref) async {
  ref.watch(authEpochProvider);
  final token = await ref.watch(deviceTokenOrNullProvider);
  if (token == null) throw const DeviceApiException(401);
  return ref.watch(deviceServiceProvider).fetchRoster(token);
});

final registeredDevicesProvider =
    FutureProvider.autoDispose<List<RegisteredDevice>>((ref) {
      ref.watch(authEpochProvider);
      ref.watch(settingsProvider.select((settings) => settings.storeId));
      return ref.watch(deviceServiceProvider).listDevices();
    }, retry: (_, _) => null);

final pairingCodesProvider = FutureProvider.autoDispose
    .family<List<PairingCode>, String>((ref, storeId) {
      ref.watch(authEpochProvider);
      return ref.watch(deviceServiceProvider).listPairingCodes(storeId);
    }, retry: (_, _) => null);
