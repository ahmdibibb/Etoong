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

  group('pindah cabang', () {
    test(
      'cabang kedua menjalankan ulang kedua tahap untuk tokonya sendiri',
      () async {
        final onboarding = _SwitchingOnboarding(
          buildOnboarding(step: BusinessSetupStep.ready),
        );
        final service = _PerStoreService();
        final container = ProviderContainer(
          overrides: [
            currentUserProvider.overrideWithValue(_user()),
            businessOnboardingProvider.overrideWith(() => onboarding),
            bootstrapServiceProvider.overrideWithValue(service),
          ],
        );
        addTearDown(container.dispose);

        await container.read(businessOnboardingProvider.future);
        expect(await container.read(bootstrapProvider.notifier).run(), isTrue);

        onboarding.current = buildOnboarding(
          step: BusinessSetupStep.ready,
          storeId: 'store-2',
        );
        container.invalidate(businessOnboardingProvider);
        await container.read(businessOnboardingProvider.future);

        final done = await container.read(bootstrapProvider.notifier).run();

        expect(done, isTrue);
        expect(
          service.ran,
          containsAll(<String>{
            '${BootstrapService.taskProfile}@store-2',
            '${BootstrapService.taskStore}@store-2',
          }),
        );
        expect(service.readyStores, ['store-1', 'store-2']);
        expect(container.read(bootstrapProvider).hasFailure, isFalse);
      },
    );

    test(
      'ulang tahap gagal di cabang kedua tidak memakai hasil cabang pertama',
      () async {
        final onboarding = _SwitchingOnboarding(
          buildOnboarding(step: BusinessSetupStep.ready),
        );
        final service = _PerStoreService(
          failOnce: {'${BootstrapService.taskStore}@store-2'},
        );
        final container = ProviderContainer(
          overrides: [
            currentUserProvider.overrideWithValue(_user()),
            businessOnboardingProvider.overrideWith(() => onboarding),
            bootstrapServiceProvider.overrideWithValue(service),
          ],
        );
        addTearDown(container.dispose);

        await container.read(businessOnboardingProvider.future);
        await container.read(bootstrapProvider.notifier).run();

        onboarding.current = buildOnboarding(
          step: BusinessSetupStep.ready,
          storeId: 'store-2',
        );
        container.invalidate(businessOnboardingProvider);
        await container.read(businessOnboardingProvider.future);

        expect(await container.read(bootstrapProvider.notifier).run(), isFalse);
        final retried = await container
            .read(bootstrapProvider.notifier)
            .run(failedOnly: true);

        expect(retried, isTrue);
        expect(service.readyStores.last, 'store-2');
      },
    );
  });
}

/// Meniru [BootstrapService]: `markReady` hanya berhasil bila kedua tahap
/// sudah dijalankan untuk toko yang sama.
class _PerStoreService extends BootstrapService {
  _PerStoreService({Set<String> failOnce = const {}})
    : _failOnce = {...failOnce};

  final Set<String> _failOnce;
  final ran = <String>{};
  final readyStores = <String>[];

  @override
  Future<void> runTask({
    required String taskId,
    required String userId,
    required String storeId,
  }) async {
    final key = '$taskId@$storeId';
    if (_failOnce.remove(key)) throw StateError('gagal sekali');
    ran.add(key);
  }

  @override
  Future<void> markReady(String userId, String storeId) async {
    if (!ran.contains('${BootstrapService.taskProfile}@$storeId') ||
        !ran.contains('${BootstrapService.taskStore}@$storeId')) {
      throw StateError('Cache bootstrap belum lengkap');
    }
    readyStores.add(storeId);
  }
}

class _SwitchingOnboarding extends FakeBusinessOnboardingNotifier {
  _SwitchingOnboarding(BusinessOnboarding super.initial) : current = initial;

  BusinessOnboarding current;

  @override
  Future<BusinessOnboarding?> build() async => current;
}
