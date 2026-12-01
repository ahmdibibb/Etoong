import 'dart:async';

import 'package:etoong/config/app_access.dart';
import 'package:etoong/features/business_onboarding/models/business_onboarding.dart';
import 'package:etoong/features/business_onboarding/providers/bootstrap_provider.dart';
import 'package:etoong/features/business_onboarding/providers/business_onboarding_provider.dart';
import 'package:etoong/features/business_onboarding/services/bootstrap_service.dart';
import 'package:etoong/features/devices/providers/device_connect_provider.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/pin/models/pin_models.dart';
import 'package:etoong/features/pin/providers/pin_providers.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/services/auth_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _user = User(
  id: 'user-1',
  appMetadata: {},
  userMetadata: {},
  aud: 'authenticated',
  createdAt: '2026-01-01T00:00:00Z',
  email: 'owner@example.com',
  emailConfirmedAt: '2026-01-01T00:00:00Z',
);

const _onboarding = BusinessOnboarding(
  profileId: 'profile-1',
  fullName: 'Owner',
  email: 'owner@example.com',
  storeId: 'store-1',
  storeName: 'Usaha Uji',
  step: BusinessSetupStep.ready,
);

class _Onboarding extends BusinessOnboardingNotifier {
  @override
  Future<BusinessOnboarding?> build() async => _onboarding;
}

class _Bootstrap implements BootstrapService {
  @override
  Future<bool> isReady(String userId, String storeId) async => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StoreAccess extends StoreAccessNotifier {
  _StoreAccess(this.result);

  final Future<StoreAccess> result;

  @override
  Future<StoreAccess> build() => result;
}

ProviderContainer _container({
  required bool pending,
  String role = 'owner',
  Future<StoreAccess>? access,
  String? token,
  bool tokenError = false,
  User? user = _user,
  MyPinStatus pin = const MyPinStatus(hasPin: true, mustChange: false),
}) {
  final container = ProviderContainer(
    overrides: [
      authStateProvider.overrideWith((ref) => const Stream<AuthState>.empty()),
      currentUserProvider.overrideWithValue(user),
      businessOnboardingProvider.overrideWith(_Onboarding.new),
      bootstrapServiceProvider.overrideWithValue(_Bootstrap()),
      myPinStatusProvider.overrideWith((ref) async => pin),
      storeAccessProvider.overrideWith(
        () => _StoreAccess(
          access ?? Future.value(StoreAccess(role: role, permissions: {})),
        ),
      ),
      deviceTokenProvider.overrideWith((ref) async {
        if (tokenError) throw StateError('storage tidak terbaca');
        return token;
      }),
    ],
  );
  addTearDown(container.dispose);
  if (pending) {
    container.read(deviceConnectProvider.notifier).start(setup: false);
  }
  return container;
}

class _Auth implements AuthService {
  @override
  Future<AuthResponse> signIn({
    required String email,
    required String password,
  }) async => AuthResponse(user: _user);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('galat baca token tidak dianggap perangkat baru', () async {
    expect(
      await _container(
        pending: true,
        tokenError: true,
      ).read(appAccessProvider.future),
      AppAccessState.ready,
    );
  });

  test(
    'masuk email di HP tanpa token tidak memicu sambung perangkat otomatis (K44)',
    () async {
      final container = ProviderContainer(
        overrides: [
          authServiceProvider.overrideWithValue(_Auth()),
          deviceTokenProvider.overrideWith((ref) async => null),
        ],
      );
      addTearDown(container.dispose);

      expect(
        await container
            .read(authNotifierProvider.notifier)
            .signIn('owner@example.com', 'rahasia'),
        isTrue,
      );
      expect(container.read(deviceConnectProvider).pending, isFalse);
    },
  );

  test(
    'masuk email tidak menawarkan sambung saat token gagal dibaca',
    () async {
      final container = ProviderContainer(
        overrides: [
          authServiceProvider.overrideWithValue(_Auth()),
          deviceTokenProvider.overrideWith(
            (ref) async => throw StateError('storage tidak terbaca'),
          ),
        ],
      );
      addTearDown(container.dispose);

      expect(
        await container
            .read(authNotifierProvider.notifier)
            .signIn('owner@example.com', 'rahasia'),
        isTrue,
      );
      expect(container.read(deviceConnectProvider).pending, isFalse);
    },
  );

  test('penanda Owner tanpa token membuka sambung perangkat', () async {
    expect(
      await _container(pending: true).read(appAccessProvider.future),
      AppAccessState.needsDeviceConnect,
    );
  });

  test('penanda aktif menunggu peran Owner tanpa sempat ready', () async {
    final access = Completer<StoreAccess>();
    final container = _container(pending: true, access: access.future);
    final states = <AppAccessState>[];
    container.listen(appAccessProvider, (_, next) {
      if (next case AsyncData(:final value)) states.add(value);
    });

    await Future<void>.delayed(Duration.zero);
    expect(states, isEmpty);
    expect(container.read(appAccessProvider).isLoading, isTrue);

    access.complete(const StoreAccess(role: 'owner', permissions: {}));
    expect(
      await container.read(appAccessProvider.future),
      AppAccessState.needsDeviceConnect,
    );
    expect(states, [AppAccessState.needsDeviceConnect]);
  });

  test('sesi email lama tanpa penanda tidak masuk sambung perangkat', () async {
    expect(
      await _container(pending: false).read(appAccessProvider.future),
      AppAccessState.ready,
    );
  });

  test('non-Owner tidak ditawari sambung perangkat', () async {
    expect(
      await _container(
        pending: true,
        role: 'manager',
      ).read(appAccessProvider.future),
      AppAccessState.ready,
    );
  });

  test('perangkat bertoken tidak ditawari sambung lagi', () async {
    expect(
      await _container(
        pending: true,
        token: 'device-token',
      ).read(appAccessProvider.future),
      AppAccessState.ready,
    );
  });

  test('sesi masuk perangkat berakhir di layar masuk perangkat', () async {
    expect(
      await _container(
        pending: true,
        token: 'device-token',
        user: null,
      ).read(appAccessProvider.future),
      AppAccessState.needsDeviceLogin,
    );
  });

  test('PIN sementara tetap didahulukan', () async {
    expect(
      await _container(
        pending: true,
        pin: const MyPinStatus(hasPin: true, mustChange: true),
      ).read(appAccessProvider.future),
      AppAccessState.needsPinChange,
    );
  });
}
