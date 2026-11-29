import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/business_onboarding/models/business_onboarding.dart';
import '../features/business_onboarding/providers/bootstrap_provider.dart';
import '../features/business_onboarding/providers/business_onboarding_provider.dart';
import '../features/devices/providers/device_connect_provider.dart';
import '../features/devices/providers/device_providers.dart';
import '../features/pin/providers/pin_providers.dart';
import '../providers/auth_epoch_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/rbac_provider.dart';
import '../utils/startup_timeout.dart';

enum AppAccessState {
  anonymous,
  passwordRecovery,
  emailUnverified,
  needsBusinessType,
  needsBusinessProfile,
  needsInitialSync,
  needsDeviceSync,
  needsDeviceLogin,
  needsPin,
  needsPinChange,
  needsDeviceConnect,
  ready,
}

final appAccessProvider = FutureProvider<AppAccessState>((ref) async {
  ref.watch(authEpochProvider);
  final authEvent = ref.watch(authStateProvider).value?.event;
  if (authEvent == AuthChangeEvent.passwordRecovery) {
    return AppAccessState.passwordRecovery;
  }
  final user = ref.watch(currentUserProvider);
  if (user == null) {
    final token = await withStartupTimeout(
      'deviceToken',
      ref.watch(deviceTokenOrNullProvider),
    );
    return token == null
        ? AppAccessState.anonymous
        : AppAccessState.needsDeviceLogin;
  }
  if (user.emailConfirmedAt == null) return AppAccessState.emailUnverified;

  final onboarding = await withStartupTimeout(
    'businessOnboarding',
    ref.watch(businessOnboardingProvider.future),
  );
  if (onboarding == null) {
    throw StateError('Status onboarding tidak ditemukan');
  }
  switch (onboarding.step) {
    case BusinessSetupStep.needsBusinessType:
      return AppAccessState.needsBusinessType;
    case BusinessSetupStep.needsBusinessProfile:
      return AppAccessState.needsBusinessProfile;
    case BusinessSetupStep.needsInitialSync:
      return AppAccessState.needsInitialSync;
    case BusinessSetupStep.ready:
      final deviceReady = await withStartupTimeout(
        'bootstrap.isReady',
        ref.read(bootstrapServiceProvider).isReady(user.id, onboarding.storeId),
      );
      // Onboarding toko sudah selesai, hanya perangkat ini yang belum mengunduh
      // data. Ini bukan langkah wizard, jadi tidak boleh menampilkan layar 2/2.
      if (!deviceReady) return AppAccessState.needsDeviceSync;
      // Akun email wajib punya PIN 6 digit sebelum memakai aplikasi.
      final pinStatus = await withStartupTimeout(
        'myPinStatus',
        ref.watch(myPinStatusProvider.future),
      );
      if (!pinStatus.hasPin) return AppAccessState.needsPin;
      if (pinStatus.mustChange) return AppAccessState.needsPinChange;
      // Penyambungan perangkat hanya untuk sesi email milik Owner pada
      // perangkat yang belum punya token. Sesi masuk perangkat dan akun
      // lain tidak pernah melewati layar ini.
      final connect = ref.watch(deviceConnectProvider);
      if (connect.pending) {
        final access = await withStartupTimeout(
          'storeAccess',
          ref.watch(storeAccessProvider.future),
        );
        if (access.role == 'owner') {
          // Hanya pembacaan yang berhasil dan kosong yang boleh menawarkan
          // sambung otomatis. Galat penyimpanan bukan bukti perangkat baru.
          String? token;
          try {
            token = await withStartupTimeout(
              'deviceToken',
              ref.watch(deviceTokenProvider.future),
            );
          } catch (_) {
            return AppAccessState.ready;
          }
          if (token == null) return AppAccessState.needsDeviceConnect;
        }
      }
      return AppAccessState.ready;
  }
}, retry: (_, _) => null);

void retryAppAccess(WidgetRef ref) {
  ref.invalidate(deviceTokenProvider);
  ref.invalidate(businessOnboardingProvider);
  ref.invalidate(myPinStatusProvider);
  ref.invalidate(storeAccessProvider);
  ref.invalidate(appAccessProvider);
}

String? redirectForAccess({
  required AppAccessState access,
  required String location,
  String? email,
}) {
  final public =
      location == '/onboarding' ||
      location == '/login' ||
      location == '/register' ||
      location == '/device-pair' ||
      location.startsWith('/verify-email');
  final setup =
      location == '/business-type' ||
      location == '/business-profile' ||
      location == '/initial-setup' ||
      location == '/setup-progress' ||
      location == '/setup-complete';
  final transient = location == '/auth-loading' || location == '/access-error';

  return switch (access) {
    AppAccessState.anonymous => public ? null : '/login',
    AppAccessState.passwordRecovery =>
      location == '/reset-password' ? null : '/reset-password',
    AppAccessState.emailUnverified =>
      location.startsWith('/verify-email')
          ? null
          : '/verify-email?email=${Uri.encodeQueryComponent(email ?? '')}',
    AppAccessState.needsBusinessType =>
      location == '/business-profile' ? null : '/business-profile',
    AppAccessState.needsBusinessProfile =>
      location == '/business-profile' ? null : '/business-profile',
    AppAccessState.needsInitialSync =>
      location == '/initial-setup' || location == '/setup-progress'
          ? null
          : '/initial-setup',
    AppAccessState.needsDeviceSync =>
      location == '/setup-progress' || location == '/setup-complete'
          ? null
          : '/setup-progress',
    AppAccessState.needsDeviceLogin =>
      location == '/device-login' || location == '/login'
          ? null
          : '/device-login',
    AppAccessState.needsPin => location == '/set-pin' ? null : '/set-pin',
    AppAccessState.needsPinChange =>
      location == '/change-pin' ? null : '/change-pin',
    AppAccessState.needsDeviceConnect =>
      location == '/device-connect' ? null : '/device-connect',
    AppAccessState.ready =>
      public ||
              transient ||
              location == '/set-pin' ||
              location == '/change-pin' ||
              location == '/device-login' ||
              (setup && location != '/setup-complete')
          ? '/home'
          : null,
  };
}
