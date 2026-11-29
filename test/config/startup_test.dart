import 'dart:async';

import 'package:etoong/app.dart';
import 'package:etoong/config/app_access.dart';
import 'package:etoong/config/app_router.dart';
import 'package:etoong/features/business_onboarding/models/business_onboarding.dart';
import 'package:etoong/features/business_onboarding/models/business_type.dart';
import 'package:etoong/features/business_onboarding/providers/business_onboarding_provider.dart';
import 'package:etoong/features/business_onboarding/providers/business_types_provider.dart';
import 'package:etoong/features/devices/models/device_models.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/devices/services/device_storage.dart';
import 'package:etoong/features/lock/widgets/lock_host.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/branch_provider.dart';
import 'package:etoong/providers/connectivity_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _deadline = Duration(seconds: 10);
const _initialAuth = AuthState(AuthChangeEvent.initialSession, null);
const _user = User(
  id: 'user-startup',
  appMetadata: {},
  userMetadata: {},
  aud: 'authenticated',
  createdAt: '',
  emailConfirmedAt: '2026-11-27T00:00:00Z',
);
final _restoredAuth = AuthState(
  AuthChangeEvent.initialSession,
  Session(accessToken: 'akses-uji', tokenType: 'bearer', user: _user),
);
const _initialSync = BusinessOnboarding(
  profileId: 'uji',
  fullName: 'Owner',
  email: 'owner@example.test',
  storeId: 'toko',
  storeName: 'Toko',
  step: BusinessSetupStep.needsInitialSync,
);

class _SecureStorage extends FlutterSecureStorage {
  _SecureStorage(this.readValue);

  final Future<String?> Function() readValue;

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) => readValue();
}

class _Onboarding extends BusinessOnboardingNotifier {
  _Onboarding(this.fetch);

  final Future<BusinessOnboarding?> Function() fetch;

  @override
  Future<BusinessOnboarding?> build() => fetch();
}

class _Access extends StoreAccessNotifier {
  @override
  Future<StoreAccess> build() async =>
      const StoreAccess(role: '', permissions: {});
}

class _Branches extends BranchesNotifier {
  @override
  Future<List<Branch>> build() async => const [];
}

class _Settings extends SettingsNotifier {
  @override
  SettingsState build() => SettingsState.initial();
}

Future<ProviderContainer> _startApp(
  WidgetTester tester, {
  Stream<AuthState> Function()? auth,
  Future<String?> Function()? readToken,
  Future<BusinessOnboarding?> Function()? onboarding,
  List<MethodCall>? platformCalls,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({'device_storage_installed': true});

  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(
    const MethodChannel('dev.fluttercommunity.plus/connectivity_status'),
    (_) async => null,
  );
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    platformCalls?.add(call);
    return null;
  });
  final container = ProviderContainer(
    overrides: [
      authStateProvider.overrideWith(
        (_) => auth?.call() ?? Stream.value(_initialAuth),
      ),
      currentUserProvider.overrideWithValue(onboarding == null ? null : _user),
      profileProvider.overrideWith((_) async => null),
      isOfflineProvider.overrideWithValue(true),
      settingsProvider.overrideWith(_Settings.new),
      storeAccessProvider.overrideWith(_Access.new),
      branchesProvider.overrideWith(_Branches.new),
      deviceStorageProvider.overrideWithValue(
        DeviceStorage(storage: _SecureStorage(readToken ?? () async => null)),
      ),
      deviceRosterProvider.overrideWith(
        (_) async => (storeId: 'uji', employees: <DeviceEmployee>[]),
      ),
      if (onboarding != null)
        businessOnboardingProvider.overrideWith(() => _Onboarding(onboarding)),
      businessTypesProvider.overrideWith(
        (_) async => BusinessTypesCatalog.empty,
      ),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const App()),
  );
  await tester.pump();
  return container;
}

Future<void> _expectTimeout(WidgetTester tester) async {
  final spinner = find.byType(CircularProgressIndicator);
  expect(spinner, findsOneWidget);
  expect(tester.getSize(spinner).shortestSide, greaterThanOrEqualTo(24));
  await tester.pump(_deadline - const Duration(milliseconds: 1));
  expect(find.text('Coba lagi'), findsNothing);
  await tester.pump(const Duration(milliseconds: 1));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  expect(find.text('Coba lagi'), findsOneWidget);
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets(
    'galat baca token tidak membuat startup menganggap mode pemilik',
    (tester) async {
      final container = await _startApp(
        tester,
        readToken: () async {
          throw PlatformException(code: 'read_failed');
        },
      );
      await tester.pump(const Duration(milliseconds: 400));

      expect(container.read(deviceTokenProvider).hasError, isTrue);
      expect(container.read(cashierModeProvider), isNull);
      expect(
        container.read(appAccessProvider).asData?.value,
        AppAccessState.anonymous,
      );
      expect(find.text('Coba lagi'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'baca token menggantung menampilkan galat dan bisa dicoba ulang',
    (tester) async {
      final stalled = Completer<String?>();
      var attempts = 0;
      final container = await _startApp(
        tester,
        readToken: () => ++attempts == 1 ? stalled.future : Future.value(null),
      );

      await _expectTimeout(tester);
      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();

      expect(attempts, 2);
      expect(
        container.read(appAccessProvider).requireValue,
        AppAccessState.anonymous,
      );
      expect(find.text('Coba lagi'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('event auth pertama yang absen membatasi tunggu LockHost', (
    tester,
  ) async {
    var subscriptions = 0;
    await _startApp(
      tester,
      auth: () => Stream.multi((events) {
        if (++subscriptions > 1) events.add(_initialAuth);
      }),
    );

    await _expectTimeout(tester);
    await tester.tap(find.text('Coba lagi'));
    await tester.pumpAndSettle();

    expect(subscriptions, 2);
    expect(find.text('Coba lagi'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'token menggantung saat pemulihan sesi membuat LockHost tetap menutup layar',
    (tester) async {
      final stalled = Completer<String?>();
      var attempts = 0;
      await _startApp(
        tester,
        auth: () => Stream.value(_restoredAuth),
        onboarding: () async => _initialSync,
        readToken: () => ++attempts == 1 ? stalled.future : Future.value(null),
      );

      await _expectTimeout(tester);
      expect(find.text('Sesi belum dapat diperiksa.'), findsOneWidget);
      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();

      expect(attempts, 2);
      expect(find.text('Coba lagi'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'onboarding menggantung menampilkan galat dan memulai fetch baru',
    (tester) async {
      final stalled = Completer<BusinessOnboarding?>();
      var attempts = 0;
      final container = await _startApp(
        tester,
        onboarding: () =>
            ++attempts == 1 ? stalled.future : Future.value(_initialSync),
      );

      await _expectTimeout(tester);
      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();

      expect(attempts, 2);
      expect(
        container.read(appAccessProvider).requireValue,
        AppAccessState.needsInitialSync,
      );
      expect(find.text('Coba lagi'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('galat akses tetap terlihat saat sesi perangkat terkunci', (
    tester,
  ) async {
    final stalled = Completer<BusinessOnboarding?>();
    await _startApp(
      tester,
      auth: () => Stream.value(_restoredAuth),
      onboarding: () => stalled.future,
      readToken: () async => 'token-uji',
    );
    await tester.pump();
    expect(find.text('Coba lagi'), findsNothing);

    await tester.pump(_deadline);
    await tester.pump();
    expect(find.text('Coba lagi'), findsOneWidget);
    expect(
      find.text('Status akun belum dapat dimuat. Periksa koneksi.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Selamat datang dan kode pasang mengizinkan lanskap di HP', (
    tester,
  ) async {
    final calls = <MethodCall>[];
    final container = await _startApp(tester, platformCalls: calls);
    await tester.pumpAndSettle();
    final router = container.read(routerProvider);
    List<dynamic> getOrientations() => calls
        .where((call) => call.method == 'SystemChrome.setPreferredOrientations')
        .map((call) => call.arguments)
        .toList();

    for (final path in ['/onboarding', '/device-pair']) {
      router.go(path);
      await tester.pumpAndSettle();
      expect(getOrientations().lastOrNull, [
        'DeviceOrientation.portraitUp',
        'DeviceOrientation.landscapeLeft',
        'DeviceOrientation.landscapeRight',
      ], reason: path);
    }
    router.go('/login');
    await tester.pumpAndSettle();
    expect(getOrientations().last, ['DeviceOrientation.portraitUp']);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'redirect awal dan orientasi login perangkat tidak memicu rebuild berulang',
    (tester) async {
      final token = Completer<String?>();
      final platformCalls = <MethodCall>[];
      var builds = 0;
      debugOnRebuildDirtyWidget = (element, _) {
        if (element.widget is LockHost) builds++;
      };
      addTearDown(() => debugOnRebuildDirtyWidget = null);
      final container = await _startApp(
        tester,
        readToken: () => token.future,
        platformCalls: platformCalls,
      );
      expect(tester.takeException(), isNull);

      token.complete('token-uji');
      await tester.pumpAndSettle();
      expect(
        container
            .read(routerProvider)
            .routerDelegate
            .currentConfiguration
            .uri
            .path,
        '/device-login',
      );
      expect(builds, inInclusiveRange(1, 8));
      expect(
        platformCalls.where(
          (call) => call.method == 'SystemChrome.setPreferredOrientations',
        ),
        hasLength(1),
      );

      final settledBuilds = builds;
      for (var frame = 0; frame < 20; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(builds, settledBuilds);
      expect(tester.takeException(), isNull);
    },
  );
}
