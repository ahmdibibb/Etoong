import 'dart:async';

import 'package:etoong/config/app_access.dart';
import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/activity_log/models/activity_log_entry.dart';
import 'package:etoong/features/activity_log/providers/activity_log_provider.dart';
import 'package:etoong/features/activity_log/repositories/activity_log_repository.dart';
import 'package:etoong/features/business_overview/models/business_overview.dart';
import 'package:etoong/features/business_overview/providers/business_overview_provider.dart';
import 'package:etoong/features/business_overview/repositories/business_overview_repository.dart';
import 'package:etoong/features/business_overview/screens/business_overview_screen.dart';
import 'package:etoong/features/cash_shift/providers/cash_register_status_provider.dart';
import 'package:etoong/features/devices/models/device_models.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/devices/screens/device_settings_screen.dart';
import 'package:etoong/features/devices/services/device_service.dart';
import 'package:etoong/features/employees/models/team_member.dart';
import 'package:etoong/features/employees/providers/team_providers.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/models/financial_report.dart';
import 'package:etoong/models/register.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/branch_provider.dart';
import 'package:etoong/providers/connectivity_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/register_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/providers/workspace_provider.dart';
import 'package:etoong/widgets/anchored_select.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeSettings extends SettingsNotifier {
  @override
  SettingsState build() => SettingsState.initial().copyWith(
    storeId: 'store',
    storeName: 'Cabang Utama',
    isLoaded: true,
  );
}

class _FakeBranches extends BranchesNotifier {
  _FakeBranches({this.multiple = true});

  final bool multiple;
  String? switchedTo;

  @override
  Future<List<Branch>> build() async => [
    const Branch(
      id: 'store',
      organizationId: 'org',
      organizationName: 'Usaha Uji Panjang',
      name: 'Cabang Utama',
      inventoryEnabled: true,
      isActive: true,
      role: 'owner',
      isCurrent: true,
      canManage: true,
    ),
    if (multiple)
      const Branch(
        id: 'outlet',
        organizationId: 'org',
        organizationName: 'Usaha Uji Panjang',
        name: 'Cabang Kedua',
        inventoryEnabled: true,
        isActive: true,
        role: 'owner',
        isCurrent: false,
        canManage: true,
      ),
  ];

  @override
  Future<String?> switchBranch(String storeId) async {
    switchedTo = storeId;
    return null;
  }
}

class _FakeDevices implements DeviceService {
  int calls = 0;
  String? lastPassword;
  Object? error;
  Completer<RegisteredDevice>? completer;

  @override
  Future<List<RegisteredDevice>> listDevices() async => const [];

  @override
  Future<List<PairingCode>> listPairingCodes(String storeId) async =>
      const [];

  @override
  Future<RegisteredDevice> registerDevice({
    String? name,
    String? password,
  }) async {
    calls++;
    lastPassword = password;
    if (completer != null) return completer!.future;
    if (error != null) throw error!;
    return const RegisteredDevice(id: 'dev-1', name: 'Kasir Tablet');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAuth extends AuthNotifier {
  bool signedOut = false;

  @override
  Future<void> signOut() async {
    signedOut = true;
  }
}

class _FakeTeam extends TeamListNotifier {
  _FakeTeam(this.members);
  final List<TeamMember> members;

  @override
  Future<List<TeamMember>> build() async => members;
}

class _FakeSelectedRegister extends SelectedRegisterNotifier {
  @override
  Future<Register?> build() async => null;
}

class _FakeOverviewRepo extends BusinessOverviewRepository {
  @override
  Future<BusinessOverview> fetchOverview({int days = 7}) async =>
      BusinessOverview(
        generatedAt: DateTime.utc(2026, 12, 3, 9, 0),
        days: days,
        totals: const BusinessOverviewTotals(
          netSalesToday: 0,
          transactionCountToday: 0,
          voidedCountToday: 0,
          voidedAmountToday: 0,
          netSalesRange: 0,
          openShiftCount: 0,
          staleOpenShiftCount: 0,
          lowStockCount: 0,
        ),
        stores: const [
          BusinessOverviewStore(
            storeId: 'store',
            name: 'Cabang Utama',
            netSalesToday: 0,
            transactionCountToday: 0,
            voidedCountToday: 0,
            voidedAmountToday: 0,
            netSalesRange: 0,
            daily: [],
            openShiftCount: 0,
            staleOpenShiftCount: 0,
            lowStockCount: 0,
          ),
        ],
      );
}

class _FakeLogRepo extends ActivityLogRepository {
  @override
  Future<List<ActivityLogEntry>> fetchActivityLog({
    List<String>? storeIds,
    String? actorId,
    List<String>? actions,
    List<String>? excludeActions,
    DateTime? beforeCreatedAt,
    String? beforeId,
    int limit = 50,
  }) async => const [];
}

class _TestHarness {
  _TestHarness({
    required this.devices,
    required this.branches,
    required this.auth,
  });

  final _FakeDevices devices;
  final _FakeBranches branches;
  final _FakeAuth auth;
}

Future<_TestHarness> _pumpScreen(
  WidgetTester tester, {
  Size size = const Size(1280, 800),
  double scale = 1.0,
  bool fromOverview = false,
  bool multiple = true,
  bool offline = false,
  OwnerWorkspace workspace = OwnerWorkspace.pusat,
  List<TeamMember> team = const [
    TeamMember(
      employeeId: 'emp-1',
      userId: 'kasir-1',
      name: 'Sari',
      role: 'cashier',
      branchNames: ['Cabang Utama'],
      branchIds: ['store'],
      isActive: true,
      status: 'active',
      isInternal: true,
      hasAccount: true,
    ),
  ],
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final devices = _FakeDevices();
  final branches = _FakeBranches(multiple: multiple);
  final auth = _FakeAuth();

  final router = GoRouter(
    initialLocation: fromOverview ? '/home' : '/settings/perangkat',
    routes: [
      GoRoute(
        path: '/home',
        builder: (_, _) => const BusinessOverviewScreen(),
      ),
      GoRoute(
        path: '/settings/perangkat',
        builder: (_, _) => const DeviceSettingsScreen(),
      ),
      GoRoute(
        path: '/device-connect',
        builder: (_, _) => const Scaffold(body: Text('at /device-connect')),
      ),
      GoRoute(
        path: '/settings/karyawan',
        builder: (_, _) => const Scaffold(body: Text('at /settings/karyawan')),
      ),
      GoRoute(
        path: '/device-login',
        builder: (_, _) => const Scaffold(body: Text('at /device-login')),
      ),
    ],
  );
  addTearDown(router.dispose);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        currentRoleProvider.overrideWithValue('owner'),
        canProvider(Perm.storeSettings).overrideWithValue(true),
        canProvider(Perm.shiftManage).overrideWithValue(true),
        canProvider(Perm.posSell).overrideWithValue(true),
        settingsProvider.overrideWith(_FakeSettings.new),
        isOfflineProvider.overrideWithValue(offline),
        branchesProvider.overrideWith(() => branches),
        deviceServiceProvider.overrideWithValue(devices),
        deviceTokenProvider.overrideWith((_) async => null),
        teamListProvider.overrideWith(() => _FakeTeam(team)),
        currentUserIdProvider.overrideWithValue('pemilik-uji'),
        currentUserProvider.overrideWithValue(null),
        profileProvider.overrideWith((_) async => null),
        hasEmailMembersProvider.overrideWithValue(false),
        cashRegisterStatusProvider.overrideWithValue(
          const CashRegisterStatus(CashRegisterMode.closed),
        ),
        authNotifierProvider.overrideWith(() => auth),
        workspaceProvider.overrideWith(() => WorkspaceNotifier(workspace)),
        authorizedRegistersProvider.overrideWith((_) async => const []),
        selectedRegisterProvider.overrideWith(_FakeSelectedRegister.new),
        appAccessProvider.overrideWith(
          (_) async => AppAccessState.needsDeviceLogin,
        ),
        businessOverviewRepositoryProvider.overrideWithValue(
          _FakeOverviewRepo(),
        ),
        businessFinancialReportProvider.overrideWith(
          (_, _) async => FinancialReport.fromJson({
            'totals': {'net_sales': 0, 'transaction_count': 0},
            'daily': const [],
          }),
        ),
        activityLogRepositoryProvider.overrideWithValue(_FakeLogRepo()),
      ],
      child: MaterialApp.router(
        theme: AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return _TestHarness(devices: devices, branches: branches, auth: auth);
}

Future<void> _openDialog(WidgetTester tester) async {
  final cta = find.text('Jadikan perangkat ini kasir outlet');
  await tester.scrollUntilVisible(cta, 180);
  await tester.ensureVisible(cta);
  await tester.pumpAndSettle();
  await tester.tap(cta);
  await tester.pumpAndSettle();
}

void _expectTarget(WidgetTester tester, Finder finder) {
  final size = tester.getSize(finder);
  expect(size.width, greaterThanOrEqualTo(48), reason: finder.toString());
  expect(size.height, greaterThanOrEqualTo(48), reason: finder.toString());
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('BUG-1 pendaftaran kasir selesai saat dialognya sudah dilepas', (
    tester,
  ) async {
    final harness = await _pumpScreen(tester, multiple: false);
    final registration = harness.devices.completer =
        Completer<RegisteredDevice>();
    await _openDialog(tester);
    final dialog = find.byType(Dialog);
    final router = GoRouter.of(tester.element(dialog));
    await tester.enterText(find.byType(TextField), 'sandi-uji');
    await tester.tap(find.widgetWithText(FilledButton, 'Jadikan kasir outlet'));
    await tester.pump();
    expect(harness.devices.calls, 1);
    router.go('/settings/karyawan');
    await tester.pumpAndSettle();
    expect(dialog, findsNothing);

    registration.complete(
      const RegisteredDevice(id: 'dev-1', name: 'Kasir Tablet'),
    );
    await tester.pumpAndSettle();

    expect(harness.auth.signedOut, isTrue);
    expect(find.text('at /device-login'), findsOneWidget);
  });

  testWidgets(
    'memicu dari Pengaturan Perangkat membuka dialog terpusat (tanpa /device-connect) & mendaftar ke /device-login',
    (tester) async {
      final harness = await _pumpScreen(tester);
      await _openDialog(tester);

      expect(find.byType(Dialog), findsOneWidget);
      expect(find.text('at /device-connect'), findsNothing);
      expect(find.text('Jadikan perangkat ini kasir outlet'), findsWidgets);
      expect(
        find.text(
          'HP ini akan menjadi perangkat kasir. Pemilik memantau dari perangkat lain.',
        ),
        findsOneWidget,
      );
      final dialogCard = find
          .descendant(
            of: find.byType(Dialog),
            matching: find.byType(Material),
          )
          .first;
      expect(tester.getSize(dialogCard).width, lessThanOrEqualTo(480));
      final dialogOutletSelect = find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(AnchoredSelect<String>),
      );
      expect(dialogOutletSelect, findsOneWidget);

      // Pilih outlet kedua lewat AnchoredSelect di dalam dialog.
      await tester.tap(dialogOutletSelect);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(MenuItemButton, 'Cabang Kedua'));
      await tester.pumpAndSettle();

      // Outlet kedua tidak punya karyawan (Sari hanya di store): kondisi C2 muncul di dalam dialog.
      expect(find.text('Belum ada karyawan'), findsOneWidget);
      expect(
        find.widgetWithText(FilledButton, 'Tambah karyawan'),
        findsOneWidget,
      );

      // Kembalikan ke Cabang Utama -> kolom sandi & toggle tampilkan muncul.
      await tester.tap(dialogOutletSelect);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(MenuItemButton, 'Cabang Utama'));
      await tester.pumpAndSettle();

      final passwordField = find.widgetWithText(TextField, 'Kata sandi Pemilik');
      expect(passwordField, findsOneWidget);
      expect(tester.widget<TextField>(passwordField).obscureText, isTrue);

      final toggle = find.byTooltip('Tampilkan kata sandi');
      _expectTarget(tester, toggle);
      await tester.tap(toggle);
      await tester.pump();
      expect(tester.widget<TextField>(passwordField).obscureText, isFalse);

      await tester.enterText(passwordField, 'rahasia-owner');
      await tester.pump();
      final submit = find.widgetWithText(FilledButton, 'Jadikan kasir outlet');
      _expectTarget(tester, submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();

      expect(harness.devices.calls, 1);
      expect(harness.devices.lastPassword, 'rahasia-owner');
      expect(harness.auth.signedOut, isTrue);
      expect(find.text('at /device-login'), findsOneWidget);
    },
  );

  testWidgets(
    'memicu dari Ringkasan Usaha membuka dialog yang sama, mendukung switch outlet, error & Coba lagi',
    (tester) async {
      final harness = await _pumpScreen(
        tester,
        fromOverview: true,
        team: const [
          TeamMember(
            employeeId: 'emp-2',
            userId: 'kasir-2',
            name: 'Budi',
            role: 'cashier',
            branchNames: ['Cabang Kedua'],
            branchIds: ['outlet'],
            isActive: true,
            status: 'active',
            isInternal: true,
            hasAccount: true,
          ),
        ],
      );
      await _openDialog(tester);

      expect(find.byType(Dialog), findsOneWidget);
      expect(find.text('at /device-connect'), findsNothing);
      // Di PUSAT dengan banyak cabang: belum preselect, tombol nonaktif, C2 belum jalan.
      expect(find.text('Pilih outlet'), findsOneWidget);
      expect(find.text('Cabang aktif sekarang'), findsNothing);
      expect(find.text('Belum ada karyawan'), findsNothing);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Jadikan kasir outlet'),
            )
            .onPressed,
        isNull,
      );

      // Pilih Cabang Utama (tanpa karyawan) -> C2 muncul.
      await tester.tap(find.byType(AnchoredSelect<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(MenuItemButton, 'Cabang Utama'));
      await tester.pumpAndSettle();
      expect(find.text('Belum ada karyawan'), findsOneWidget);

      await tester.tap(find.byType(AnchoredSelect<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(MenuItemButton, 'Cabang Kedua'));
      await tester.pumpAndSettle();

      final passwordField = find.widgetWithText(TextField, 'Kata sandi Pemilik');
      expect(passwordField, findsOneWidget);
      await tester.enterText(passwordField, 'salah-dulu');
      harness.devices.error = Exception('Jaringan bermasalah');

      await tester.tap(
        find.widgetWithText(FilledButton, 'Jadikan kasir outlet'),
      );
      await tester.pumpAndSettle();

      expect(harness.devices.calls, 1);
      expect(find.byType(Dialog), findsOneWidget);
      final retry = find.widgetWithText(FilledButton, 'Coba lagi');
      expect(retry, findsOneWidget);
      _expectTarget(tester, retry);

      harness.devices.error = null;
      await tester.enterText(passwordField, 'benar-sekarang');
      await tester.tap(retry);
      await tester.pumpAndSettle();

      expect(harness.branches.switchedTo, 'outlet');
      expect(harness.devices.calls, 2);
      expect(harness.devices.lastPassword, 'benar-sekarang');
      expect(find.text('at /device-login'), findsOneWidget);
    },
  );

  testWidgets(
    'satu cabang menampilkan outlet sebagai teks dan tombol Tambah karyawan membuka /settings/karyawan',
    (tester) async {
      await _pumpScreen(tester, multiple: false, team: const []);
      await _openDialog(tester);

      expect(find.byType(Dialog), findsOneWidget);
      expect(
        find.text(
          'HP ini akan menjadi perangkat kasir. Pemilik memantau dari perangkat lain.',
        ),
        findsOneWidget,
      );
      expect(find.byType(AnchoredSelect<String>), findsNothing);
      expect(find.textContaining('Cabang Utama'), findsWidgets);
      expect(find.text('Belum ada karyawan'), findsOneWidget);

      final addEmployee = find.widgetWithText(FilledButton, 'Tambah karyawan');
      _expectTarget(tester, addEmployee);
      await tester.tap(addEmployee);
      await tester.pumpAndSettle();

      expect(find.text('at /settings/karyawan'), findsOneWidget);
    },
  );

  for (final size in const [
    Size(360, 800),
    Size(393, 851),
    Size(1024, 720),
    Size(1280, 800),
  ]) {
    for (final scale in const [1.0, 1.5, 2.0]) {
      testWidgets(
        'Layout dialog ${size.width.toInt()}x${size.height.toInt()} x $scale tanpa overflow',
        (tester) async {
          await _pumpScreen(tester, size: size, scale: scale);
          await _openDialog(tester);

          expect(tester.takeException(), isNull);
          expect(find.byType(Dialog), findsOneWidget);
          final dialogCard = find
              .descendant(
                of: find.byType(Dialog),
                matching: find.byType(Material),
              )
              .first;
          final cardRect = tester.getRect(dialogCard);
          expect(cardRect.width, lessThanOrEqualTo(480));
          expect(
            (cardRect.left - (size.width - cardRect.right)).abs(),
            lessThanOrEqualTo(1.5),
          );
          _expectTarget(
            tester,
            find.widgetWithText(TextButton, 'Batal'),
          );
          _expectTarget(
            tester,
            find.widgetWithText(FilledButton, 'Jadikan kasir outlet'),
          );
          expect(
            tester
                .widget<FilledButton>(
                  find.widgetWithText(FilledButton, 'Jadikan kasir outlet'),
                )
                .onPressed,
            isNull,
          );

          final trigger = find.descendant(
            of: find.byType(Dialog),
            matching: find.byKey(const ValueKey('anchored-select-trigger')),
          );
          await tester.ensureVisible(trigger);
          await tester.pumpAndSettle();
          await tester.tap(trigger);
          await tester.pumpAndSettle();
          await tester.tap(find.widgetWithText(MenuItemButton, 'Cabang Utama'));
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          _expectTarget(
            tester,
            find.widgetWithText(FilledButton, 'Jadikan kasir outlet'),
          );
          _expectTarget(
            tester,
            find.byTooltip('Tampilkan kata sandi'),
          );
        },
      );
    }
  }

  testWidgets(
    'di workspace outlet, outlet sedang dibuka terpilih awal tanpa subtitle Cabang aktif sekarang',
    (tester) async {
      await _pumpScreen(tester, workspace: OwnerWorkspace.outlet);
      await _openDialog(tester);

      expect(find.byType(Dialog), findsOneWidget);
      expect(find.text('Pilih outlet'), findsNothing);
      expect(find.text('Cabang aktif sekarang'), findsNothing);
      expect(
        tester.widget<AnchoredSelect<String>>(
          find.descendant(
            of: find.byType(Dialog),
            matching: find.byType(AnchoredSelect<String>),
          ),
        ).value,
        'store',
      );
      expect(
        find.widgetWithText(TextField, 'Kata sandi Pemilik'),
        findsOneWidget,
      );
    },
  );
}
