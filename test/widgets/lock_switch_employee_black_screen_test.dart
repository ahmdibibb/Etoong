import 'dart:async';
import 'dart:convert';

import 'package:etoong/app.dart';
import 'package:etoong/config/app_router.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/business_onboarding/models/business_onboarding.dart';
import 'package:etoong/features/business_onboarding/providers/business_onboarding_provider.dart';
import 'package:etoong/features/business_onboarding/repositories/business_onboarding_repository.dart';
import 'package:etoong/features/cash_shift/models/cash_shift.dart';
import 'package:etoong/features/cash_shift/providers/cash_register_status_provider.dart';
import 'package:etoong/features/cash_shift/providers/cash_shift_providers.dart';
import 'package:etoong/features/devices/models/device_models.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/devices/services/device_service.dart';
import 'package:etoong/features/devices/services/device_storage.dart';
import 'package:etoong/features/devices/widgets/employee_pin_entry_panel.dart';
import 'package:etoong/features/employees/providers/team_providers.dart';
import 'package:etoong/features/lock/widgets/lock_host.dart';
import 'package:etoong/features/pin/models/pin_models.dart';
import 'package:etoong/features/pin/providers/pin_providers.dart';
import 'package:etoong/features/pin/repositories/pin_repository.dart';
import 'package:etoong/features/pin/widgets/default_pin_reminder.dart';
import 'package:etoong/features/pin/widgets/pin_pad.dart';
import 'package:etoong/features/rekap_kas/providers/rekap_kas_providers.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/models/financial_report.dart';
import 'package:etoong/models/product.dart';
import 'package:etoong/models/product_category.dart';
import 'package:etoong/models/profile.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/branch_provider.dart';
import 'package:etoong/providers/connectivity_provider.dart';
import 'package:etoong/providers/product_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/register_provider.dart';
import 'package:etoong/providers/report_provider.dart';
import 'package:etoong/providers/saved_order_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/providers/transaction_provider.dart';
import 'package:etoong/services/rbac_service.dart';
import 'package:etoong/widgets/branch_employee_header.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../support/main_navigation_fixtures.dart';

Session _sessionFor(String userId, String sessionId, {int iat = 1000}) {
  final payload = base64Url
      .encode(
        utf8.encode(
          jsonEncode({
            'sub': userId,
            'session_id': sessionId,
            'iat': iat,
            'amr': [
              {'method': 'password', 'timestamp': iat},
            ],
          }),
        ),
      )
      .replaceAll('=', '');
  return Session(
    accessToken: 'header.$payload.sig',
    tokenType: 'bearer',
    user: User(
      id: userId,
      email: '$userId@example.test',
      emailConfirmedAt: '2026-01-01T00:00:00Z',
      appMetadata: const {},
      userMetadata: const {},
      aud: 'authenticated',
      createdAt: '2026-01-01T00:00:00Z',
    ),
  );
}

class _ActorSpec {
  const _ActorSpec({
    required this.id,
    required this.name,
    required this.role,
    required this.isDefaultPin,
  });

  final String id;
  final String name;
  final String role;
  final bool isDefaultPin;
  bool get mustChangePin => false;
}

class _FakeEnv {
  _FakeEnv({
    required this.actors,
    required String initialActorId,
    this.tokenLoader,
    this.accessDelay,
  }) : activeUserId = initialActorId,
       sessionSeq = 1;

  final Map<String, _ActorSpec> actors;
  final Future<String?> Function()? tokenLoader;
  final Future<void> Function(String userId)? accessDelay;

  String activeUserId;
  int sessionSeq;
  String? deviceToken = 'dev-tok-1';
  final authController = StreamController<AuthState>.broadcast();

  _ActorSpec get active => actors[activeUserId]!;

  Session currentSession() =>
      _sessionFor(activeUserId, 'sess-$activeUserId-$sessionSeq', iat: 1000 + sessionSeq);

  Future<void> switchUser(
    String employeeId, {
    AuthChangeEvent event = AuthChangeEvent.signedIn,
  }) async {
    activeUserId = employeeId;
    sessionSeq++;
    authController.add(AuthState(event, currentSession()));
  }

  void dispose() => authController.close();
}

class _FakeDeviceStorage extends DeviceStorage {
  _FakeDeviceStorage(this.env);
  final _FakeEnv env;
  String? lastEmployee;

  @override
  Future<void> ensureInstalled() async {}

  @override
  Future<String?> readToken() async => env.deviceToken;

  @override
  Future<String?> readDeviceId() async => env.deviceToken == null ? null : 'dev-1';

  @override
  Future<String?> readLastEmployee() async => lastEmployee;

  @override
  Future<void> saveLastEmployee(String? id, {String? name}) async {
    lastEmployee = id;
  }

  @override
  Future<void> clearToken() async {
    env.deviceToken = null;
  }

  @override
  Future<void> clearRevokedToken() async {
    env.deviceToken = null;
  }
}

class _FakeDeviceService implements DeviceService {
  _FakeDeviceService(this.env, {this.loginEvent = AuthChangeEvent.signedIn});
  final _FakeEnv env;
  final AuthChangeEvent loginEvent;

  @override
  Future<DeviceRoster> fetchRoster(String token) async => (
    storeId: 'outlet',
    employees: [
      for (final actor in env.actors.values)
        DeviceEmployee(
          employeeId: actor.id,
          name: actor.name,
          locked: false,
          pinIsDefault: actor.isDefaultPin,
        ),
    ],
  );

  @override
  Future<void> login({
    required String token,
    required String employeeId,
    required String pin,
  }) async {
    await env.switchUser(employeeId, event: loginEvent);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakePinRepository implements PinRepository {
  _FakePinRepository(this.env);
  final _FakeEnv env;
  final boolChanged = <String>{};

  @override
  Future<MyPinStatus> getStatus() async {
    final a = env.active;
    return MyPinStatus.fromJson({
      'has_pin': true,
      'is_default': a.isDefaultPin && !boolChanged.contains(a.id),
      'must_change': a.mustChangePin,
    });
  }

  @override
  Future<PinCheckResult> verify(String pin, {String? purpose}) async =>
      const PinCheckResult(ok: true);

  @override
  Future<PinCheckResult> changePin(String oldPin, String newPin) async {
    boolChanged.add(env.activeUserId);
    return const PinCheckResult(ok: true);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeRbacService implements RbacService {
  _FakeRbacService(this.env);
  final _FakeEnv env;

  @override
  Future<StoreAccess> fetchAccess() async {
    await env.accessDelay?.call(env.activeUserId);
    return navigationAccess(env.active.role);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeOnboardingRepo implements BusinessOnboardingRepository {
  _FakeOnboardingRepo(this.env);
  final _FakeEnv env;

  @override
  Future<BusinessOnboarding> fetch() async => BusinessOnboarding(
    profileId: env.activeUserId,
    fullName: env.active.name,
    email: '${env.activeUserId}@example.test',
    storeId: 'outlet',
    storeName: outletName,
    businessType: 'fnb',
    businessTypeCode: 'fnb',
    step: BusinessSetupStep.ready,
    completedAt: DateTime(2026),
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _DynamicBranches extends BranchesNotifier {
  _DynamicBranches(this.env);
  final _FakeEnv env;

  @override
  Future<List<Branch>> build() async =>
      navigationBranches(canManage: env.active.role == StoreRole.owner || env.active.role == StoreRole.manager);
}

class _StubSettings extends SettingsNotifier {
  @override
  SettingsState build() =>
      SettingsState.initial().copyWith(storeName: outletName, isLoaded: true);
}

class _StubProducts extends ProductsNotifier {
  @override
  Future<List<Product>> build() async => const [];
}

class _StubCategories extends ProductCategoriesNotifier {
  @override
  Future<List<ProductCategory>> build() async => const [];
}

class _StubSavedOrders extends SavedOrderNotifier {
  @override
  List<SavedOrder> build() => const [];
}

class _StubActiveShift extends ActiveShiftNotifier {
  @override
  Future<CashShift?> build() async => null;
}

class _StubShiftHistory extends ShiftHistoryNotifier {
  @override
  Future<List<CashShift>> build() async => const [];
}

Future<ProviderContainer> _pumpRealApp(
  WidgetTester tester,
  _FakeEnv env, {
  AuthChangeEvent firstAuthEvent = AuthChangeEvent.signedIn,
  AuthChangeEvent loginAuthEvent = AuthChangeEvent.signedIn,
}) async {
  SharedPreferences.setMockInitialValues({
    'device_storage_installed': true,
    for (final id in env.actors.keys) 'bootstrap_v1.${id}_outlet.ready': true,
  });
  final storage = _FakeDeviceStorage(env);
  final pinRepo = _FakePinRepository(env);
  final rbac = _FakeRbacService(env);
  final onboarding = _FakeOnboardingRepo(env);

  final container = ProviderContainer(
    retry: (_, _) => null,
    overrides: [
      authStateProvider.overrideWith((_) async* {
        yield AuthState(firstAuthEvent, env.currentSession());
        yield* env.authController.stream;
      }),
      currentUserProvider.overrideWith((ref) {
        ref.watch(authStateProvider);
        return env.currentSession().user;
      }),
      profileProvider.overrideWith(
        (_) => Profile(
          id: env.activeUserId,
          fullName: env.active.name,
          email: '${env.activeUserId}@example.test',
          createdAt: DateTime(2026),
        ),
      ),
      settingsProvider.overrideWith(_StubSettings.new),
      isOfflineProvider.overrideWithValue(false),
      hasEmailMembersProvider.overrideWithValue(false),
      cashRegisterStatusProvider.overrideWithValue(
        const CashRegisterStatus(CashRegisterMode.open),
      ),
      productsProvider.overrideWith(_StubProducts.new),
      productCategoriesProvider.overrideWith(_StubCategories.new),
      savedOrdersProvider.overrideWith(_StubSavedOrders.new),
      activeShiftProvider.overrideWith(_StubActiveShift.new),
      shiftHistoryProvider.overrideWith(_StubShiftHistory.new),
      authorizedRegistersProvider.overrideWith((_) => const []),
      dailySalesProvider.overrideWith((_) => const []),
      recentTransactionsProvider.overrideWith((_) => const []),
      todayStatsProvider.overrideWith((_) => const {'count': 0, 'total': 0}),
      todaySummaryProvider.overrideWithValue(
        AsyncError(StateError('Ringkasan tidak tersedia'), StackTrace.empty),
      ),
      reportDataProvider.overrideWith((_) => FinancialReport.fromJson(const {})),
      deviceStorageProvider.overrideWithValue(storage),
      deviceTokenProvider.overrideWith((ref) async {
        if (env.tokenLoader != null) return env.tokenLoader!();
        return env.deviceToken;
      }),
      deviceServiceProvider.overrideWithValue(
        _FakeDeviceService(env, loginEvent: loginAuthEvent),
      ),
      pinRepositoryProvider.overrideWithValue(pinRepo),
      rbacServiceProvider.overrideWithValue(rbac),
      businessOnboardingRepositoryProvider.overrideWithValue(onboarding),
      branchesProvider.overrideWith(() => _DynamicBranches(env)),
      openShiftsOverviewProvider.overrideWith((_, _) async => const []),
    ],
  );
  addTearDown(container.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const App(),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

void _assertRenderedNotBlackScreen(
  WidgetTester tester,
  ProviderContainer container, {
  required String stage,
}) {
  expect(
    tester.takeException(),
    isNull,
    reason: 'Tidak boleh ada exception pada tahap: $stage',
  );
  expect(
    find.byType(Scaffold),
    findsWidgets,
    reason: 'Scaffold harus ada (bukan layar hitam kosong) pada tahap: $stage',
  );
  final router = container.read(routerProvider);
  final navState = router.routerDelegate.navigatorKey.currentState;
  expect(
    navState,
    isNotNull,
    reason: 'Router Navigator harus terpasang pada tahap: $stage',
  );
  final offstages = tester.widgetList<Offstage>(find.byType(Offstage)).toList();
  final lockHostExists = find.byType(LockHost).evaluate().isNotEmpty;
  final reminderExists = find.byType(DefaultPinReminder).evaluate().isNotEmpty;
  expect(lockHostExists, isTrue, reason: 'LockHost harus terpasang: $stage');
  expect(reminderExists, isTrue, reason: 'DefaultPinReminder harus terpasang: $stage');
  // Pastikan bila router child Offstage, overlay lock screen tampil (bukan semua Offstage tanpa konten).
  final allHiddenWithoutLock =
      offstages.isNotEmpty &&
      offstages.every((o) => o.offstage) &&
      find.byType(EmployeePinEntryPanel).evaluate().isEmpty;
  expect(
    allHiddenWithoutLock,
    isFalse,
    reason: 'LockHost menyembunyikan router tanpa panel PIN pada tahap: $stage',
  );
}

Future<void> _selectEmployee(WidgetTester tester, String targetName) async {
  final selector = find.ancestor(
    of: find.byIcon(Icons.arrow_drop_down),
    matching: find.byType(OutlinedButton),
  );
  await tester.tap(selector.first);
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(MenuItemButton, targetName));
  await tester.pumpAndSettle();
}

Future<void> _enterPinDigits(WidgetTester tester, String pin) async {
  for (final ch in pin.split('')) {
    await tester.tap(find.descendant(of: find.byType(PinPad), matching: find.text(ch)));
    await tester.pump();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  final actors = {
    'kasir-a': const _ActorSpec(
      id: 'kasir-a',
      name: 'Kasir Andi',
      role: StoreRole.cashier,
      isDefaultPin: false,
    ),
    'manajer-b': const _ActorSpec(
      id: 'manajer-b',
      name: 'Manajer Budi (PIN 123456)',
      role: StoreRole.manager,
      isDefaultPin: true,
    ),
    'gudang-c': const _ActorSpec(
      id: 'gudang-c',
      name: 'Staf Citra',
      role: StoreRole.warehouse,
      isDefaultPin: false,
    ),
  };

  testWidgets('H-a (Nanti): lock -> ganti ke karyawan PIN bawaan -> ketuk Nanti tetap tampil normal', (
    tester,
  ) async {
    final env = _FakeEnv(actors: actors, initialActorId: 'kasir-a');
    addTearDown(env.dispose);

    final container = await _pumpRealApp(tester, env);
    _assertRenderedNotBlackScreen(tester, container, stage: 'awal kasir-a');

    // Kunci layar via header (di tablet menu samping juga punya Kunci layar).
    await tester.tap(
      find.descendant(
        of: find.byType(BranchEmployeeHeader),
        matching: find.byTooltip('Kunci layar'),
      ),
    );
    await tester.pumpAndSettle();
    _assertRenderedNotBlackScreen(tester, container, stage: 'terkunci');

    // Pilih Manajer Budi (PIN bawaan, isDefault: true, mustChange: false)
    await _selectEmployee(tester, 'Manajer Budi (PIN 123456)');
    await _enterPinDigits(tester, '123456');

    // Pump frame-by-frame selama transisi unlock + redirect + DefaultPinReminder
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      _assertRenderedNotBlackScreen(tester, container, stage: 'frame transisi #$i');
    }
    await tester.pumpAndSettle();
    _assertRenderedNotBlackScreen(tester, container, stage: 'setelah settle sebelum dialog');

    expect(find.text('PIN Anda masih 123456. Ganti sekarang?'), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, 'Nanti'));
    await tester.pumpAndSettle();
    _assertRenderedNotBlackScreen(tester, container, stage: 'setelah ketuk Nanti');
    expect(container.read(routerProvider).state.uri.path, '/dashboard');

    // Pastikan tombol menu samping permanen tetap berfungsi dengan shell stabil.
    await tester.tap(find.byTooltip('Buka menu').first);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tablet-side-menu')), findsOneWidget);
    expect(find.byTooltip('Sempitkan menu'), findsOneWidget);
    _assertRenderedNotBlackScreen(tester, container, stage: 'menu tablet melebar');
  });

  testWidgets('H-a (Ganti): lock -> ganti ke karyawan PIN bawaan -> ketuk Ganti dan selesai', (
    tester,
  ) async {
    final env = _FakeEnv(actors: actors, initialActorId: 'kasir-a');
    addTearDown(env.dispose);

    final container = await _pumpRealApp(tester, env);
    await tester.tap(
      find.descendant(
        of: find.byType(BranchEmployeeHeader),
        matching: find.byTooltip('Kunci layar'),
      ),
    );
    await tester.pumpAndSettle();

    await _selectEmployee(tester, 'Manajer Budi (PIN 123456)');
    await _enterPinDigits(tester, '123456');
    await tester.pumpAndSettle();

    expect(find.text('PIN Anda masih 123456. Ganti sekarang?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Ganti'));
    await tester.pumpAndSettle();
    _assertRenderedNotBlackScreen(tester, container, stage: 'sheet ganti PIN terbuka');

    // Tutup modal ganti PIN (atau selesaikan) agar kembali ke layar utama.
    Navigator.of(
      container.read(routerProvider).routerDelegate.navigatorKey.currentContext!,
    ).pop();
    await tester.pumpAndSettle();
    _assertRenderedNotBlackScreen(tester, container, stage: 'setelah sheet ganti PIN ditutup');
  });

  testWidgets('H-b: peralihan peran /pos <-> /dashboard (termasuk Gudang K49) dan akses lambat via /home', (
    tester,
  ) async {
    Completer<void>? gate;
    final env = _FakeEnv(
      actors: actors,
      initialActorId: 'kasir-a',
      accessDelay: (userId) async {
        if (gate != null && !gate!.isCompleted) await gate!.future;
      },
    );
    addTearDown(env.dispose);

    final container = await _pumpRealApp(tester, env);
    expect(container.read(routerProvider).state.uri.path, '/pos');

    Future<void> switchOnLock(String name, String expectedPath) async {
      await tester.tap(
      find.descendant(
        of: find.byType(BranchEmployeeHeader),
        matching: find.byTooltip('Kunci layar'),
      ),
    );
      await tester.pumpAndSettle();
      gate = Completer<void>();
      await _selectEmployee(tester, name);
      await _enterPinDigits(tester, '123456');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      _assertRenderedNotBlackScreen(tester, container, stage: 'menunggu access -> $name');
      gate!.complete();
      await tester.pumpAndSettle();
      _assertRenderedNotBlackScreen(tester, container, stage: 'selesai -> $name');
      expect(container.read(routerProvider).state.uri.path, expectedPath);
      if (find.text('Nanti').evaluate().isNotEmpty) {
        await tester.tap(find.widgetWithText(TextButton, 'Nanti'));
        await tester.pumpAndSettle();
        _assertRenderedNotBlackScreen(tester, container, stage: 'tutup pengingat $name');
      }
    }

    await switchOnLock('Manajer Budi (PIN 123456)', '/dashboard');
    // K49: peran Gudang masuk ke Beranda Gudang (/dashboard).
    await switchOnLock('Staf Citra', '/dashboard');
    await switchOnLock('Kasir Andi', '/pos');
  });

  testWidgets('H-c: pergantian sesi saat deviceTokenProvider loading/invalidate & restored session lock', (
    tester,
  ) async {
    var tokenLoads = 0;
    Completer<String?>? slowToken;
    final env = _FakeEnv(
      actors: actors,
      initialActorId: 'kasir-a',
      tokenLoader: () async {
        tokenLoads++;
        if (slowToken != null) return slowToken.future;
        return 'dev-tok-1';
      },
    );
    addTearDown(env.dispose);

    // Boot dengan initialSession -> guardRestoredSession mengunci saat startup.
    final container = await _pumpRealApp(
      tester,
      env,
      firstAuthEvent: AuthChangeEvent.initialSession,
      loginAuthEvent: AuthChangeEvent.tokenRefreshed,
    );
    _assertRenderedNotBlackScreen(tester, container, stage: 'startup guardRestoredSession');
    expect(tokenLoads, greaterThanOrEqualTo(1));

    // Invalidate deviceTokenProvider tepat sebelum ganti karyawan ke PIN bawaan.
    slowToken = Completer<String?>();
    container.invalidate(deviceTokenProvider);
    await tester.pump();
    _assertRenderedNotBlackScreen(tester, container, stage: 'deviceTokenProvider loading saat terkunci');

    // Selesaikan token sambil beralih ke Manajer Budi
    slowToken.complete('dev-tok-1');
    slowToken = null;
    await tester.pumpAndSettle();

    await _selectEmployee(tester, 'Manajer Budi (PIN 123456)');
    await _enterPinDigits(tester, '123456');
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      _assertRenderedNotBlackScreen(tester, container, stage: 'transisi H-c #$i');
    }
    await tester.pumpAndSettle();
    _assertRenderedNotBlackScreen(tester, container, stage: 'selesai H-c');
    expect(container.read(routerProvider).state.uri.path, '/dashboard');
  });
}
