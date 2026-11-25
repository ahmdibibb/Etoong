import 'package:etoong/features/business_onboarding/models/business_onboarding.dart';
import 'package:etoong/features/business_onboarding/providers/bootstrap_provider.dart';
import 'package:etoong/features/business_onboarding/providers/business_onboarding_provider.dart';
import 'package:etoong/features/business_onboarding/screens/system_preparation_screen.dart';
import 'package:etoong/features/devices/providers/device_connect_provider.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'pk05_fixtures.dart';

class _FakeBootstrap extends BootstrapNotifier {
  int runs = 0;

  @override
  Future<bool> run({bool failedOnly = false}) async {
    runs += 1;
    state = state.copyWith(isComplete: true);
    return true;
  }
}

Future<_FakeBootstrap> _pump(
  WidgetTester tester, {
  required BusinessSetupStep step,
}) async {
  tester.view.physicalSize = const Size(480, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final bootstrap = _FakeBootstrap();
  final router = GoRouter(
    initialLocation: '/setup-progress',
    routes: [
      GoRoute(
        path: '/setup-progress',
        builder: (_, _) => const SystemPreparationScreen(),
      ),
      GoRoute(
        path: '/setup-complete',
        builder: (_, _) => const Scaffold(body: Text('layar-sukses-wizard')),
      ),
    ],
  );
  addTearDown(router.dispose);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        businessOnboardingProvider.overrideWith(
          () => FakeBusinessOnboardingNotifier(buildOnboarding(step: step)),
        ),
        bootstrapProvider.overrideWith(() => bootstrap),
        deviceTokenProvider.overrideWith((ref) async => null),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return bootstrap;
}

void main() {
  testWidgets(
    'akun lama atau perangkat baru: tanpa "Langkah 2 dari 2" dan tanpa layar '
    'sukses wizard',
    (tester) async {
      final bootstrap = await _pump(tester, step: BusinessSetupStep.ready);

      expect(bootstrap.runs, 1);
      expect(find.text('Menyiapkan perangkat ini'), findsOneWidget);
      expect(find.text('Langkah 2 dari 2'), findsNothing);
      expect(find.text('Persiapan sistem'), findsNothing);
      // Router memindahkan ke aplikasi setelah akses siap; layar ini tidak
      // memaksa pengguna melewati layar sukses onboarding.
      expect(find.text('layar-sukses-wizard'), findsNothing);
    },
  );

  testWidgets('wizard onboarding tetap berakhir di layar sukses', (
    tester,
  ) async {
    final bootstrap = await _pump(
      tester,
      step: BusinessSetupStep.needsInitialSync,
    );

    expect(bootstrap.runs, 1);
    expect(find.text('layar-sukses-wizard'), findsOneWidget);
  });

  testWidgets('judul wizard tampil bersama penanda langkah', (tester) async {
    tester.view.physicalSize = const Size(480, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final bootstrap = _FakeBootstrap();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          businessOnboardingProvider.overrideWith(
            () => FakeBusinessOnboardingNotifier(
              buildOnboarding(step: BusinessSetupStep.needsInitialSync),
            ),
          ),
          bootstrapProvider.overrideWith(() => _NeverCompletes()),
        ],
        child: const MaterialApp(home: SystemPreparationScreen()),
      ),
    );
    await tester.pump();

    expect(bootstrap.runs, 0);
    expect(find.text('Langkah 2 dari 2'), findsOneWidget);
    expect(find.text('Persiapan sistem'), findsOneWidget);
  });

  for (final token in [null, 'device-token']) {
    testWidgets('penanda sambung setup untuk token $token', (tester) async {
      tester.view.physicalSize = const Size(480, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final router = GoRouter(
        initialLocation: '/setup-progress',
        routes: [
          GoRoute(
            path: '/setup-progress',
            builder: (_, _) => const SystemPreparationScreen(),
          ),
          GoRoute(
            path: '/setup-complete',
            builder: (_, _) =>
                const Scaffold(body: Text('layar-sukses-wizard')),
          ),
        ],
      );
      addTearDown(router.dispose);

      final container = ProviderContainer(
        overrides: [
          businessOnboardingProvider.overrideWith(
            () => FakeBusinessOnboardingNotifier(
              buildOnboarding(step: BusinessSetupStep.needsInitialSync),
            ),
          ),
          bootstrapProvider.overrideWith(_FakeBootstrap.new),
          deviceTokenProvider.overrideWith((ref) async => token),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('layar-sukses-wizard'), findsOneWidget);
      expect(container.read(deviceConnectProvider).pending, token == null);
      expect(container.read(deviceConnectProvider).setup, token == null);
    });
  }
}

class _NeverCompletes extends BootstrapNotifier {
  @override
  Future<bool> run({bool failedOnly = false}) async => false;
}
