import 'package:etoong/features/business_onboarding/models/business_onboarding.dart';
import 'package:etoong/features/business_onboarding/providers/bootstrap_provider.dart';
import 'package:etoong/features/business_onboarding/providers/business_onboarding_provider.dart';
import 'package:etoong/features/business_onboarding/services/bootstrap_service.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'pk05_fixtures.dart';

class _FakeService extends BootstrapService {
  int marked = 0;

  @override
  Future<void> runTask({
    required String taskId,
    required String userId,
    required String storeId,
  }) async {}

  @override
  Future<void> markReady(String userId, String storeId) async {
    marked += 1;
  }
}

class _CountingOnboarding extends FakeBusinessOnboardingNotifier {
  _CountingOnboarding(super.initial, {this.completeResult = true});

  final bool completeResult;
  int completes = 0;

  @override
  Future<bool> complete() async {
    completes += 1;
    return completeResult;
  }
}

User _user() => const User(
  id: 'user-1',
  appMetadata: {},
  userMetadata: {},
  aud: 'authenticated',
  createdAt: '2026-01-01T00:00:00Z',
);

ProviderContainer _container(
  _CountingOnboarding onboarding,
  _FakeService service,
) {
  final container = ProviderContainer(
    overrides: [
      currentUserProvider.overrideWithValue(_user()),
      businessOnboardingProvider.overrideWith(() => onboarding),
      bootstrapServiceProvider.overrideWithValue(service),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  test(
    'toko yang sudah selesai onboarding tidak memanggil RPC penyelesaian',
    () async {
      final onboarding = _CountingOnboarding(
        buildOnboarding(step: BusinessSetupStep.ready),
      );
      final service = _FakeService();
      final container = _container(onboarding, service);
      await container.read(businessOnboardingProvider.future);

      final done = await container.read(bootstrapProvider.notifier).run();

      expect(done, isTrue);
      expect(service.marked, 1);
      // RPC penyelesaian hanya milik pemilik dan tidak perlu untuk perangkat.
      expect(onboarding.completes, 0);
      expect(container.read(bootstrapProvider).isComplete, isTrue);
    },
  );

  test('wizard onboarding tetap memanggil RPC penyelesaian sekali', () async {
    final onboarding = _CountingOnboarding(
      buildOnboarding(step: BusinessSetupStep.needsInitialSync),
    );
    final container = _container(onboarding, _FakeService());
    await container.read(businessOnboardingProvider.future);

    final done = await container.read(bootstrapProvider.notifier).run();

    expect(done, isTrue);
    expect(onboarding.completes, 1);
  });

  test(
    'penyelesaian gagal menandai tahap gagal agar tombol ulang muncul',
    () async {
      final onboarding = _CountingOnboarding(
        buildOnboarding(step: BusinessSetupStep.needsInitialSync),
        completeResult: false,
      );
      final container = _container(onboarding, _FakeService());
      await container.read(businessOnboardingProvider.future);

      final done = await container.read(bootstrapProvider.notifier).run();

      final state = container.read(bootstrapProvider);
      expect(done, isFalse);
      expect(state.isComplete, isFalse);
      expect(state.hasFailure, isTrue);
      expect(state.isRunning, isFalse);
    },
  );
}
