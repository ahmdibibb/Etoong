import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/business_onboarding/models/business_onboarding.dart';
import 'package:etoong/features/business_onboarding/providers/bootstrap_provider.dart';
import 'package:etoong/features/business_onboarding/providers/business_onboarding_provider.dart';
import 'package:etoong/features/business_onboarding/providers/business_types_provider.dart';
import 'package:etoong/features/business_onboarding/screens/business_info_screen.dart';
import 'package:etoong/features/business_onboarding/screens/initial_setup_screen.dart';
import 'package:etoong/features/business_onboarding/screens/setup_complete_screen.dart';
import 'package:etoong/features/business_onboarding/screens/system_preparation_screen.dart';
import 'package:etoong/features/business_onboarding/services/bootstrap_service.dart';
import 'package:etoong/features/devices/models/device_models.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/regions/providers/region_provider.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../features/business_onboarding/pk05_fixtures.dart';

const _viewports = <Size>[
  Size(360, 800),
  Size(420, 900),
  Size(600, 960),
  Size(768, 1024),
  Size(1024, 768),
  Size(1280, 800),
];

const _scales = <double>[1.0, 1.5, 2.0];

class _Access extends StoreAccessNotifier {
  _Access(this.permissions);

  final Set<String> permissions;

  @override
  Future<StoreAccess> build() async =>
      StoreAccess(role: StoreRole.owner, permissions: permissions);
}

class _IdleBootstrap extends BootstrapNotifier {
  @override
  BootstrapState build() => const BootstrapState(
    tasks: [
      BootstrapTaskState(
        id: BootstrapService.taskProfile,
        label: 'Memvalidasi profil pemilik',
      ),
      BootstrapTaskState(
        id: BootstrapService.taskStore,
        label: 'Menyinkronkan konfigurasi usaha',
      ),
    ],
  );

  @override
  Future<bool> run({bool failedOnly = false}) async => false;
}

Future<void> _pump(
  WidgetTester tester,
  Widget screen,
  Size size,
  double textScale,
) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final router = GoRouter(
    initialLocation: '/layar',
    routes: [
      GoRoute(path: '/layar', builder: (_, _) => screen),
      GoRoute(
        path: '/initial-setup',
        builder: (_, _) => const Scaffold(body: Text('tujuan')),
      ),
      GoRoute(
        path: '/setup-progress',
        builder: (_, _) => const Scaffold(body: Text('tujuan')),
      ),
      GoRoute(
        path: '/setup-complete',
        builder: (_, _) => const Scaffold(body: Text('tujuan')),
      ),
      GoRoute(
        path: '/dashboard',
        builder: (_, _) => const Scaffold(body: Text('tujuan')),
      ),
    ],
  );

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        businessOnboardingProvider.overrideWith(
          () => FakeBusinessOnboardingNotifier(
            buildOnboarding(step: BusinessSetupStep.needsInitialSync),
          ),
        ),
        businessTypesProvider.overrideWith((ref) async => buildCatalog()),
        regionCatalogProvider.overrideWith((ref) async => buildRegions()),
        bootstrapProvider.overrideWith(_IdleBootstrap.new),
        storeAccessProvider.overrideWith(() => _Access({Perm.storeSettings})),
        registeredDevicesProvider.overrideWith(
          (ref) async => <RegisteredDevice>[],
        ),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
          ),
          child: child ?? const SizedBox.shrink(),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  final screens = <String, Widget>{
    'layar 1/2 informasi usaha': const BusinessInfoScreen(),
    'layar 2/2 pengaturan awal': const InitialSetupScreen(),
    'persiapan sistem': const SystemPreparationScreen(),
    'layar sukses': SetupCompleteScreen(onNavigate: (_) {}),
  };

  for (final entry in screens.entries) {
    for (final size in _viewports) {
      for (final scale in _scales) {
        testWidgets(
          '${entry.key} aman pada ${size.width.toInt()}x${size.height.toInt()} skala $scale',
          (tester) async {
            await _pump(tester, entry.value, size, scale);
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  }

  for (final entry in screens.entries) {
    testWidgets('${entry.key} aman pada lanskap ponsel', (tester) async {
      await _pump(tester, entry.value, const Size(800, 360), 1.0);
      expect(tester.takeException(), isNull);
    });
  }
}