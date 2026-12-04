import 'dart:async';

import 'package:etoong/config/app_access.dart';
import 'package:etoong/features/devices/models/device_models.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/devices/screens/device_settings_screen.dart';
import 'package:etoong/features/devices/screens/this_device_settings_screen.dart';
import 'package:etoong/features/devices/services/device_service.dart';
import 'package:etoong/features/devices/widgets/make_cashier_device_dialog.dart';
import 'package:etoong/features/devices/widgets/device_pairing_codes_section.dart';
import 'package:etoong/features/devices/services/device_storage.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/cash_shift/providers/cash_register_status_provider.dart';
import 'package:etoong/features/employees/models/team_member.dart';
import 'package:etoong/features/employees/providers/team_providers.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/models/register.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/branch_provider.dart';
import 'package:etoong/providers/connectivity_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/providers/register_provider.dart';
import 'package:etoong/providers/workspace_provider.dart';
import 'package:etoong/screens/settings/settings_screen.dart';
import 'package:etoong/widgets/anchored_select.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _Auth extends AuthNotifier {
  int exits = 0;

  @override
  Future<void> signOut() async => exits++;
}

class _Storage implements DeviceStorage {
  _Storage(this.id);
  String? id;
  String? token = 'token-uji';

  @override
  Future<String?> readDeviceId() async => id;

  @override
  Future<void> clearToken() async {
    token = null;
    id = null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Settings extends SettingsNotifier {
  _Settings(this.error);

  final Object? error;

  @override
  SettingsState build() => SettingsState.initial().copyWith(
    storeId: 'store',
    storeName: 'Cabang Utama',
  );

  @override
  Future<bool> updateAutoLockMinutes(int minutes) async {
    if (error case final failure?) throw failure;
    state = state.copyWith(autoLockMinutes: minutes);
    return true;
  }
}

class _Devices implements DeviceService {
  _Devices({this.sessionsDeleted = true});

  final bool sessionsDeleted;
  String? lastName;
  String? lastPassword;
  String? revokedId;
  String? unlockedId;
  bool verifiedPassword = false;
  String? pairingStore;
  String? revokedCode;
  Object? createPairingError;
  Completer<void>? createGate;
  Completer<void>? revokeCodeGate;
  Completer<void>? revokeDeviceGate;
  Completer<void>? listDevicesGate;
  int deviceReads = 0;
  int codeReads = 0;
  final pairingCodes = <PairingCode>[];

  @override
  Future<List<PairingCode>> listPairingCodes(String storeId) async {
    codeReads++;
    return [...pairingCodes];
  }

  @override
  Future<CreatedPairingCode> createPairingCode(
    String storeId,
    String password,
  ) async {
    if (createPairingError case final error?) throw error;
    pairingStore = storeId;
    await createGate?.future;
    final expiresAt = DateTime(2026, 12, 4, 13, 30);
    pairingCodes.add(
      PairingCode(
        id: 'pair-id',
        createdAt: DateTime(2026, 12, 2, 13, 30),
        expiresAt: expiresAt,
      ),
    );
    return (
      id: 'pair-id',
      code: 'ABC-DEF',
      expiresAt: expiresAt,
      storeId: storeId,
    );
  }

  @override
  Future<void> revokePairingCode(String id) async {
    revokedCode = id;
    await revokeCodeGate?.future;
    pairingCodes.removeWhere((code) => code.id == id);
  }

  final devices = [
    RegisteredDevice(
      id: 'existing',
      name: 'Kasir Depan',
      lastUsedAt: DateTime(2026, 11, 20, 10, 35),
    ),
  ];

  @override
  Future<List<RegisteredDevice>> listDevices() async {
    deviceReads++;
    await listDevicesGate?.future;
    return [...devices];
  }

  @override
  Future<RegisteredDevice> registerDevice({
    String? name,
    String? password,
  }) async {
    lastName = name;
    lastPassword = password;
    final device = RegisteredDevice(
      id: 'new',
      name: name ?? 'Perangkat 1 · Usaha Uji',
    );
    devices.add(device);
    return device;
  }

  @override
  Future<bool> revokeDevice(String id, {required String password}) async {
    await verifyCurrentPassword(password);
    revokedId = id;
    await revokeDeviceGate?.future;
    devices.removeWhere((device) => device.id == id);
    return sessionsDeleted;
  }

  @override
  Future<void> verifyCurrentPassword(String password) async {
    if (password == 'salah') throw const AuthException('Sandi salah');
    verifiedPassword = true;
  }

  @override
  Future<void> unlockDevice(String id, {required String password}) async {
    unlockedId = id;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Branches extends BranchesNotifier {
  _Branches({this.multiple = false});

  final bool multiple;

  @override
  Future<List<Branch>> build() async => [
    const Branch(
      id: 'store',
      organizationId: 'org',
      organizationName: 'Usaha Uji',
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
        organizationName: 'Usaha Uji',
        name: 'Cabang Kedua',
        inventoryEnabled: true,
        isActive: true,
        role: 'owner',
        isCurrent: false,
        canManage: true,
      ),
  ];
}

class _TeamList extends TeamListNotifier {
  _TeamList(this.members);
  final List<TeamMember> members;

  @override
  Future<List<TeamMember>> build() async => members;
}

class _SelectedReg extends SelectedRegisterNotifier {
  _SelectedReg(this.initial);

  final Register? initial;

  @override
  Future<Register?> build() async => initial;

  @override
  Future<void> select(Register? register) async {
    state = AsyncData(register);
  }
}

class _Workspace extends WorkspaceNotifier {
  _Workspace(super.initial);
}

class _ReloadingAccess extends StoreAccessNotifier {
  _ReloadingAccess({this.initialLoader});

  static const owner = StoreAccess(role: 'owner', permissions: {});
  final Future<StoreAccess> Function()? initialLoader;

  @override
  Future<StoreAccess> build() async =>
      initialLoader != null ? initialLoader!() : owner;

  void reload() {
    state = const AsyncData(StoreAccess.empty);
    state = const AsyncLoading();
  }

  void fail() => state = AsyncError(Exception('gagal'), StackTrace.empty);

  void finish([StoreAccess next = owner]) => state = AsyncData(next);
}

class _TestUser extends Notifier<String?> {
  @override
  String build() => 'pemilik-uji';

  void changeAccount() => state = 'pemilik-lain';
}

final _testUser = NotifierProvider<_TestUser, String?>(_TestUser.new);

Future<_Devices> _pump(
  WidgetTester tester, {
  String role = 'owner',
  bool offline = false,
  bool sessionsDeleted = true,
  bool canChangeSettings = true,
  bool? canSelectRegister,
  _Devices? service,
  _Storage? storage,
  _Auth? auth,
  bool business = false,
  bool thisDevice = false,
  OwnerWorkspace workspace = OwnerWorkspace.pusat,
  bool multiple = false,
  Object? settingsError,
  List<TeamMember> team = const [],
  List<Register> registers = const [],
  Register? selectedRegister,
  bool withRouter = false,
  _ReloadingAccess? access,
  Widget? home,
  Future<AppAccessState> Function()? loadAppAccess,
  bool settle = true,
  bool retryAccess = true,
}) async {
  final devices = service ?? _Devices(sessionsDeleted: sessionsDeleted);
  final rolePerms = Perm.rolePermissions[role]?.toSet() ?? const <String>{};
  final allowSettings = canChangeSettings && role == StoreRole.owner;
  final allowShiftManage =
      canSelectRegister ?? rolePerms.contains(Perm.shiftManage);
  final overrides = [
    if (access == null)
      currentRoleProvider.overrideWithValue(role)
    else
      storeAccessProvider.overrideWith(() => access),
    canProvider(Perm.storeSettings).overrideWithValue(allowSettings),
    canProvider(Perm.shiftManage).overrideWithValue(allowShiftManage),
    canProvider(
      Perm.posSell,
    ).overrideWithValue(rolePerms.contains(Perm.posSell)),
    settingsProvider.overrideWith(() => _Settings(settingsError)),
    isOfflineProvider.overrideWithValue(offline),
    branchesProvider.overrideWith(() => _Branches(multiple: multiple)),
    deviceServiceProvider.overrideWithValue(devices),
    if (storage != null) deviceStorageProvider.overrideWithValue(storage),
    deviceTokenProvider.overrideWith((_) async => storage?.token),
    teamListProvider.overrideWith(() => _TeamList(team)),
    currentUserIdProvider.overrideWith((ref) => ref.watch(_testUser)),
    currentUserProvider.overrideWithValue(null),
    profileProvider.overrideWith((_) async => null),
    hasEmailMembersProvider.overrideWithValue(false),
    cashRegisterStatusProvider.overrideWithValue(
      const CashRegisterStatus(CashRegisterMode.closed),
    ),
    if (auth != null) authNotifierProvider.overrideWith(() => auth),
    if (loadAppAccess != null)
      appAccessProvider.overrideWith((_) => loadAppAccess()),
    workspaceProvider.overrideWith(() => _Workspace(workspace)),
    authorizedRegistersProvider.overrideWith((_) async => registers),
    selectedRegisterProvider.overrideWith(() => _SelectedReg(selectedRegister)),
  ];
  if (withRouter) {
    final router = GoRouter(
      initialLocation: '/settings/perangkat',
      routes: [
        GoRoute(
          path: '/settings/perangkat',
          builder: (_, _) => const DeviceSettingsScreen(),
        ),
        GoRoute(
          path: '/auth-loading',
          builder: (_, _) => const Scaffold(body: Text('Memuat sesi')),
        ),
        GoRoute(
          path: '/device-connect',
          builder: (_, _) => const Scaffold(body: Text('at /device-connect')),
        ),
        GoRoute(
          path: '/settings/karyawan',
          builder: (_, _) =>
              const Scaffold(body: Text('at /settings/karyawan')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
  } else {
    await tester.pumpWidget(
      ProviderScope(
        retry: retryAccess ? null : (_, _) => null,
        overrides: overrides,
        child: MaterialApp(
          home:
              home ??
              (business
                  ? const SettingsScreen()
                  : thisDevice
                  ? const ThisDeviceSettingsScreen()
                  : const DeviceSettingsScreen()),
        ),
      ),
    );
  }
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
  return devices;
}

Future<void> _fillDialog(
  WidgetTester tester,
  String text,
  String action,
) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.pump();
  await tester.tap(find.widgetWithText(FilledButton, action));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  for (final standalone in [false, true]) {
    testWidgets(
      'BUG-1/BUG-1b shows code after role reload without disposing section (standalone: $standalone)',
      (tester) async {
        final access = _ReloadingAccess();
        final service = _Devices()..createGate = Completer<void>();
        await _pump(
          tester,
          access: access,
          service: service,
          home: standalone
              ? const Scaffold(body: DevicePairingCodesSection())
              : null,
        );
        final section = find.byType(DevicePairingCodesSection);
        final original = tester.state(section);
        final container = ProviderScope.containerOf(tester.element(section));
        await tester.tap(find.widgetWithText(FilledButton, 'Buat kode pasang'));
        await tester.pumpAndSettle();
        await _fillDialog(tester, 'benar', 'Buat kode');
        expect(service.pairingStore, 'store');

        access.reload();
        await tester.pump();
        final loading = container.read(storeAccessProvider).isLoading;
        final role = container.read(currentRoleProvider);
        expect(loading, isTrue);
        expect(role, isEmpty);
        debugPrint(
          'BUG-1b re-auth simulasi: storeAccess.loading=$loading, role="$role"',
        );
        expect(section, findsOneWidget);
        expect(
          find.text('Hanya Pemilik yang dapat mengelola perangkat.'),
          findsNothing,
        );
        service.createGate!.complete();
        await tester.pump();
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.text('ABC-DEF'), findsNothing);

        access.finish();
        await tester.pumpAndSettle();
        expect(tester.state(section), same(original));
        expect(find.text('ABC-DEF'), findsOneWidget);
        await tester.tap(find.text('Selesai'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Berlaku sampai'), findsOneWidget);
      },
    );
  }

  testWidgets(
    'BUG-1b cold start loading/error hides access denied until role resolves',
    (tester) async {
      final completer = Completer<StoreAccess>();
      final access = _ReloadingAccess(initialLoader: () => completer.future);
      await _pump(tester, access: access, settle: false);
      await tester.pump();

      expect(
        find.text('Hanya Pemilik yang dapat mengelola perangkat.'),
        findsNothing,
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      access.fail();
      await tester.pump();
      expect(find.text('Peran belum dapat dimuat'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(
        find.text('Hanya Pemilik yang dapat mengelola perangkat.'),
        findsNothing,
      );

      access.finish(
        const StoreAccess(role: StoreRole.manager, permissions: {}),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Hanya Pemilik yang dapat mengelola perangkat.'),
        findsOneWidget,
      );
    },
  );

  for (final offline in [false, true]) {
    testWidgets('BUG-1b K1 cold role error offers retry (offline: $offline)', (
      tester,
    ) async {
      var loads = 0;
      await _pump(
        tester,
        offline: offline,
        retryAccess: false,
        access: _ReloadingAccess(
          initialLoader: () async {
            if (++loads == 1) throw StateError('gagal memuat akses');
            return _ReloadingAccess.owner;
          },
        ),
        settle: false,
      );
      await tester.pump();
      expect(find.text('Peran belum dapat dimuat'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      final retry = find.widgetWithText(TextButton, 'Coba lagi');
      final target = tester.getSize(retry);
      expect(target.width, greaterThanOrEqualTo(48));
      expect(target.height, greaterThanOrEqualTo(48));
      if (offline) {
        expect(tester.widget<TextButton>(retry).onPressed, isNull);
        expect(
          find.text('Sambungkan internet untuk memuat ulang peran.'),
          findsOneWidget,
        );
        expect(loads, 1);
      } else {
        await tester.tap(retry);
        await tester.pumpAndSettle();
        expect(loads, 2);
        expect(find.byType(DevicePairingCodesSection), findsOneWidget);
        expect(find.text('Peran belum dapat dimuat'), findsNothing);
      }
    });
  }

  testWidgets(
    'BUG-1b K1 known owner keeps codes with actions disabled on error',
    (tester) async {
      final access = _ReloadingAccess();
      final service = _Devices();
      await service.createPairingCode('store', 'uji');
      await _pump(tester, access: access, service: service);
      final section = find.byType(DevicePairingCodesSection);
      final original = tester.state(section);
      access.reload();
      await tester.pump();
      access.fail();
      await tester.pumpAndSettle();
      expect(tester.state(section), same(original));
      expect(find.textContaining('Berlaku sampai'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Buat kode pasang'),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Cabut'))
            .onPressed,
        isNull,
      );
      access.finish();
      await tester.pumpAndSettle();
      expect(tester.state(section), same(original));
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Cabut'))
            .onPressed,
        isNotNull,
      );
    },
  );

  for (final standalone in [false, true]) {
    testWidgets(
      'BUG-1b Pusat >1 outlet keeps Pilih outlet and disabled button while role reloads (standalone: $standalone)',
      (tester) async {
        final access = _ReloadingAccess();
        await _pump(
          tester,
          access: access,
          multiple: true,
          withRouter: !standalone,
          home: standalone
              ? const Scaffold(body: DevicePairingCodesSection())
              : null,
        );

        final section = find.byType(DevicePairingCodesSection);
        final original = tester.state(section);
        final selectFinder = find.descendant(
          of: section,
          matching: find.byType(AnchoredSelect<String>),
        );
        final createFinder = find.widgetWithText(
          FilledButton,
          'Buat kode pasang',
        );
        expect(
          tester.widget<AnchoredSelect<String>>(selectFinder).value,
          isNull,
        );
        expect(find.text('Pilih outlet'), findsOneWidget);
        expect(tester.widget<FilledButton>(createFinder).onPressed, isNull);

        access.reload();
        await tester.pump();
        expect(
          find.text('Hanya Pemilik yang dapat mengelola perangkat.'),
          findsNothing,
        );
        expect(section, findsOneWidget);
        expect(tester.state(section), same(original));
        expect(
          tester.widget<AnchoredSelect<String>>(selectFinder).value,
          isNull,
        );
        expect(find.text('Pilih outlet'), findsOneWidget);
        expect(tester.widget<FilledButton>(createFinder).onPressed, isNull);

        access.finish();
        await tester.pumpAndSettle();
        expect(tester.state(section), same(original));
        expect(
          tester.widget<AnchoredSelect<String>>(selectFinder).value,
          isNull,
        );
        expect(tester.widget<FilledButton>(createFinder).onPressed, isNull);
      },
    );
  }

  testWidgets(
    'BUG-1b MakeCashierDeviceDialog in Pusat >1 outlet keeps Pilih outlet while role reloads',
    (tester) async {
      final access = _ReloadingAccess();
      await _pump(
        tester,
        access: access,
        multiple: true,
        home: const Scaffold(body: MakeCashierDeviceDialog()),
      );

      final dialog = find.byType(MakeCashierDeviceDialog);
      final selectFinder = find.descendant(
        of: dialog,
        matching: find.byType(AnchoredSelect<String>),
      );
      final submitFinder = find.widgetWithText(
        FilledButton,
        'Jadikan kasir outlet',
      );
      expect(tester.widget<AnchoredSelect<String>>(selectFinder).value, isNull);
      expect(find.text('Pilih outlet'), findsOneWidget);
      expect(tester.widget<FilledButton>(submitFinder).onPressed, isNull);

      access.reload();
      await tester.pump();
      expect(tester.widget<AnchoredSelect<String>>(selectFinder).value, isNull);
      expect(find.text('Pilih outlet'), findsOneWidget);
      expect(tester.widget<FilledButton>(submitFinder).onPressed, isNull);

      access.finish();
      await tester.pumpAndSettle();
      expect(tester.widget<AnchoredSelect<String>>(selectFinder).value, isNull);
    },
  );

  testWidgets(
    'BUG-1 creation reports fallback and reloads after account change',
    (tester) async {
      final service = _Devices()..createGate = Completer<void>();
      await _pump(tester, service: service);
      final section = find.byType(DevicePairingCodesSection);
      final container = ProviderScope.containerOf(tester.element(section));
      final reads = service.codeReads;
      await tester.tap(find.widgetWithText(FilledButton, 'Buat kode pasang'));
      await tester.pumpAndSettle();
      await _fillDialog(tester, 'benar', 'Buat kode');
      container.read(_testUser.notifier).changeAccount();
      await tester.pumpAndSettle();
      service.createGate!.complete();
      await tester.pumpAndSettle();

      expect(find.text('ABC-DEF'), findsNothing);
      expect(
        find.text(
          'Kode dibuat tetapi tidak dapat ditampilkan. Cabut kode dari daftar lalu buat ulang.',
        ),
        findsOneWidget,
      );
      expect(service.codeReads, reads + 1);
      expect(find.textContaining('Berlaku sampai'), findsOneWidget);
    },
  );

  testWidgets('BUG-1 waits for the auth route before opening the code dialog', (
    tester,
  ) async {
    final authReady = Completer<AppAccessState>();
    final service = _Devices()..createGate = Completer<void>();
    await _pump(
      tester,
      service: service,
      withRouter: true,
      loadAppAccess: () => authReady.future,
    );
    final context = tester.element(find.byType(DeviceSettingsScreen));
    final router = GoRouter.of(context);
    final container = ProviderScope.containerOf(context);
    final subscription = container.listen(appAccessProvider, (_, next) {
      if (next.asData?.value == AppAccessState.ready) {
        router.go('/settings/perangkat');
      }
    });
    addTearDown(subscription.close);

    await tester.tap(find.widgetWithText(FilledButton, 'Buat kode pasang'));
    await tester.pumpAndSettle();
    await _fillDialog(tester, 'benar', 'Buat kode');
    router.go('/auth-loading');
    await tester.pumpAndSettle();
    expect(find.text('Memuat sesi'), findsOneWidget);
    service.createGate!.complete();
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);

    authReady.complete(AppAccessState.ready);
    await tester.pumpAndSettle();
    expect(find.byType(DeviceSettingsScreen), findsOneWidget);
    expect(find.text('ABC-DEF'), findsOneWidget);
  });

  testWidgets('BUG-1 times out to fallback without revealing the code later', (
    tester,
  ) async {
    final access = _ReloadingAccess();
    final service = _Devices()..createGate = Completer<void>();
    await _pump(tester, access: access, service: service);
    await tester.tap(find.widgetWithText(FilledButton, 'Buat kode pasang'));
    await tester.pumpAndSettle();
    await _fillDialog(tester, 'benar', 'Buat kode');
    access.reload();
    await tester.pump();
    service.createGate!.complete();
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Kode dibuat tetapi tidak dapat ditampilkan'),
      findsOneWidget,
    );

    access.finish();
    await tester.pumpAndSettle();
    expect(find.text('ABC-DEF'), findsNothing);
    expect(
      find.textContaining('Kode dibuat tetapi tidak dapat ditampilkan'),
      findsOneWidget,
    );
  });

  testWidgets('BUG-1 local code revoke refreshes through temporary role loss', (
    tester,
  ) async {
    final access = _ReloadingAccess();
    final service = _Devices()..revokeCodeGate = Completer<void>();
    await service.createPairingCode('store', 'uji');
    await _pump(
      tester,
      service: service,
      access: access,
      home: const Scaffold(body: DevicePairingCodesSection()),
    );
    await tester.tap(find.widgetWithText(TextButton, 'Cabut'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Cabut kode'));
    await tester.pumpAndSettle();
    access.reload();
    await tester.pump();
    service.revokeCodeGate!.complete();
    await tester.pumpAndSettle();
    access.finish();
    await tester.pumpAndSettle();

    expect(find.text('Belum ada kode pasang aktif.'), findsOneWidget);
    expect(service.codeReads, 2);
  });

  testWidgets(
    'BUG-1 polling finds a new device and waits for in-flight reads',
    (tester) async {
      final service = _Devices();
      await service.createPairingCode('store', 'uji');
      await _pump(tester, service: service);
      expect(service.deviceReads, 1);
      expect(service.codeReads, 1);
      service.pairingCodes.clear();
      service.devices.add(
        const RegisteredDevice(id: 'remote', name: 'Kasir Baru'),
      );
      service.listDevicesGate = Completer<void>();
      await tester.pump(const Duration(seconds: 15));
      await tester.pump();
      expect(service.codeReads, 2);
      expect(service.deviceReads, 2);
      await tester.pump(const Duration(seconds: 15));
      expect(service.deviceReads, 2);
      service.listDevicesGate!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Kasir Baru'), findsOneWidget);
      expect(service.deviceReads, 2);

      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      unawaited(
        navigator.push(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('Layar lain')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final hiddenCodeReads = service.codeReads;
      await tester.pump(const Duration(seconds: 30));
      expect(service.deviceReads, 2);
      expect(service.codeReads, hiddenCodeReads);
      navigator.pop();
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 30));
      expect(service.deviceReads, 2);
      expect(service.codeReads, hiddenCodeReads);
    },
  );

  testWidgets(
    'BUG-1 device revoke refreshes even after the screen is replaced',
    (tester) async {
      final service = _Devices()..revokeDeviceGate = Completer<void>();
      await _pump(tester, service: service);
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cabut perangkat'));
      await tester.pumpAndSettle();
      await _fillDialog(tester, 'benar', 'Cabut perangkat');
      expect(service.revokedId, 'existing');

      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      unawaited(
        navigator.pushReplacement(
          MaterialPageRoute<void>(builder: (_) => const DeviceSettingsScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Kasir Depan'), findsOneWidget);
      final reads = service.deviceReads;
      service.revokeDeviceGate!.complete();
      await tester.pumpAndSettle();
      expect(service.deviceReads, reads + 1);
      expect(find.text('Belum ada perangkat terdaftar.'), findsOneWidget);
    },
  );

  testWidgets('BUG-1 open again fetches the list before the next poll', (
    tester,
  ) async {
    final service = _Devices();
    await _pump(tester, service: service, home: const Scaffold());
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    void openDevices() {
      unawaited(
        navigator.push(
          MaterialPageRoute<void>(builder: (_) => const DeviceSettingsScreen()),
        ),
      );
    }

    openDevices();
    await tester.pumpAndSettle();
    expect(service.deviceReads, 1);
    navigator.pop();
    await tester.pumpAndSettle();
    service.devices.add(
      const RegisteredDevice(id: 'fresh', name: 'Kasir Baru'),
    );
    openDevices();
    await tester.pumpAndSettle();
    expect(service.deviceReads, 2);
    expect(find.text('Kasir Baru'), findsOneWidget);
  });

  testWidgets('BUG-1 foreground and phone pull refresh both lists', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(393, 851);
    addTearDown(tester.view.reset);
    final service = await _pump(tester);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 30));
    expect(service.deviceReads, 1);
    expect(service.codeReads, 1);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(service.deviceReads, 2);
    expect(service.codeReads, 2);
    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, 450),
    );
    await tester.pumpAndSettle();
    expect(service.deviceReads, 3);
    expect(service.codeReads, 3);
  });

  testWidgets(
    'BUG-1 tablet refresh detects external consumption but not local revoke',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1024, 720);
      addTearDown(tester.view.reset);
      final service = _Devices();
      await service.createPairingCode('store', 'uji');
      await _pump(tester, service: service);
      final section = find.byType(DevicePairingCodesSection);
      final refreshCodes = find.descendant(
        of: section,
        matching: find.text('Segarkan'),
      );
      final refreshDevices = find.descendant(
        of: find.byKey(const Key('registered-devices-section')),
        matching: find.text('Segarkan'),
      );
      expect(refreshCodes, findsOneWidget);
      expect(refreshDevices, findsOneWidget);
      await tester.tap(refreshDevices);
      await tester.pumpAndSettle();
      expect(service.deviceReads, 2);
      expect(service.codeReads, 1);

      await tester.tap(find.widgetWithText(TextButton, 'Cabut'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Cabut kode'));
      await tester.pumpAndSettle();
      expect(service.codeReads, 2);
      expect(service.deviceReads, 2);

      await service.createPairingCode('store', 'uji');
      await tester.tap(refreshCodes);
      await tester.pumpAndSettle();
      service.pairingCodes.clear();
      service.devices.add(
        const RegisteredDevice(id: 'other', name: 'Kasir Lain'),
      );
      await tester.tap(refreshCodes);
      await tester.pumpAndSettle();
      expect(service.codeReads, 4);
      expect(service.deviceReads, 3);
      expect(find.text('Kasir Lain'), findsOneWidget);
    },
  );

  testWidgets(
    'galat server saat menyimpan kunci otomatis dipetakan (Perangkat ini)',
    (tester) async {
      await _pump(
        tester,
        thisDevice: true,
        settingsError: const PostgrestException(
          code: '42501',
          message: 'Detail izin internal',
        ),
      );
      final dropdown = find.byType(DropdownButton<int>);
      await tester.ensureVisible(dropdown);
      await tester.tap(dropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('10 menit').last);
      await tester.pumpAndSettle();
      expect(
        find.text('Anda tidak berhak melakukan tindakan ini.'),
        findsOneWidget,
      );
      expect(find.text('Detail izin internal'), findsNothing);
      expect(find.text('Gagal menyimpan kunci otomatis.'), findsNothing);
      expect(tester.widget<DropdownButton<int>>(dropdown).value, 5);
    },
  );

  testWidgets('non-Pemilik tidak melihat bagian kode pasang', (tester) async {
    await _pump(tester, role: 'manager');
    expect(find.text('Buat kode pasang'), findsNothing);
    expect(find.text('Kode pasang aktif'), findsNothing);
  });

  for (final multiple in [false, true]) {
    testWidgets(
      'buat kode: pemilih cabang hanya untuk beberapa cabang ($multiple)',
      (tester) async {
        final service = await _pump(tester, multiple: multiple);
        final create = find.text('Buat kode pasang');
        if (multiple) {
          expect(find.text('Pilih outlet'), findsOneWidget);
          expect(find.text('Cabang aktif sekarang'), findsNothing);
          expect(
            tester
                .widget<FilledButton>(
                  find.widgetWithText(FilledButton, 'Buat kode pasang'),
                )
                .onPressed,
            isNull,
          );
          final branchTrigger = find.descendant(
            of: find.byType(DevicePairingCodesSection),
            matching: find.byKey(const ValueKey('anchored-select-trigger')),
          );
          await tester.ensureVisible(branchTrigger);
          await tester.pumpAndSettle();
          await tester.tap(branchTrigger);
          await tester.pumpAndSettle();
          await tester.tap(find.widgetWithText(MenuItemButton, 'Cabang Kedua'));
          await tester.pumpAndSettle();
        }
        await tester.scrollUntilVisible(create, 180);
        await tester.tap(create);
        await tester.pumpAndSettle();
        expect(find.text('Pilih cabang'), findsNothing);
        expect(find.text('Kata sandi Pemilik'), findsOneWidget);
        await _fillDialog(tester, 'benar', 'Buat kode');
        expect(service.pairingStore, multiple ? 'outlet' : 'store');
        expect(find.text('ABC-DEF'), findsOneWidget);
        final messenger = tester.binding.defaultBinaryMessenger;
        const share = MethodChannel('dev.fluttercommunity.plus/share');
        String? copied;
        String? shared;
        messenger.setMockMethodCallHandler(SystemChannels.platform, (
          call,
        ) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        });
        messenger.setMockMethodCallHandler(share, (call) async {
          shared = (call.arguments as Map)['text'] as String;
          return 'shared';
        });
        addTearDown(() {
          messenger.setMockMethodCallHandler(SystemChannels.platform, null);
          messenger.setMockMethodCallHandler(share, null);
        });
        await tester.tap(find.text('Salin'));
        await tester.pumpAndSettle();
        expect(copied, 'ABC-DEF');
        await tester.tap(find.text('Bagikan'));
        await tester.pumpAndSettle();
        expect(shared, contains('ABC-DEF'));
        expect(shared, contains('WIB'));
        expect(shared, contains('1. Di perangkat baru, buka aplikasi Etoong.'));
        expect(
          shared,
          contains(
            '2. Di layar awal atau layar Masuk, ketuk "Punya kode pasang?".',
          ),
        );
        expect(shared, contains('3. Masukkan kode ini sebelum batas berlaku.'));
        expect(shared, contains('Pengaturan › Keluar.'));
        await tester.tap(find.text('Selesai'));
        await tester.pumpAndSettle();
        expect(find.text('ABC-DEF'), findsNothing);

        final revoke = find.text('Cabut');
        await tester.scrollUntilVisible(revoke, 160);
        await tester.tap(revoke);
        await tester.pumpAndSettle();
        expect(service.revokedCode, isNull);
        expect(find.text('Kata sandi Pemilik'), findsNothing);
        await tester.tap(find.widgetWithText(FilledButton, 'Cabut kode'));
        await tester.pumpAndSettle();
        expect(service.revokedCode, 'pair-id');
        expect(find.text('Cabut'), findsNothing);
      },
    );
  }

  for (final (error, message) in [
    (
      const AuthException(
        'Invalid login credentials',
        code: 'invalid_credentials',
      ),
      'Kata sandi salah.',
    ),
    (
      const PostgrestException(
        message: 'Maksimal 5 kode pasang aktif',
        code: '23514',
      ),
      'Maksimal 5 kode pasang aktif',
    ),
    (
      const PostgrestException(
        message: 'Terlalu banyak aksi perangkat',
        code: '53400',
      ),
      'Terlalu banyak aksi perangkat. Coba lagi nanti.',
    ),
  ]) {
    testWidgets('galat buat kode ditampilkan: $message', (tester) async {
      await _pump(tester, service: _Devices()..createPairingError = error);
      final create = find.widgetWithText(FilledButton, 'Buat kode pasang');
      await tester.scrollUntilVisible(create, 180);
      await tester.tap(create);
      await tester.pumpAndSettle();
      await _fillDialog(tester, 'sandi', 'Buat kode');
      expect(find.text(message), findsOneWidget);
      expect(find.text('Kode pasang siap'), findsNothing);
    });
  }

  testWidgets(
    'Perangkat tidak menawarkan keluar usaha atau sembunyikan Pemilik',
    (tester) async {
      await _pump(tester, storage: _Storage('existing'));
      expect(find.text('Lepaskan perangkat ini'), findsNothing);
      expect(find.text('Tampilkan saya di daftar kasir'), findsNothing);
    },
  );

  for (final (id, password) in [
    ('existing', 'benar'),
    (null, 'benar'),
    ('existing', 'salah'),
    (null, 'salah'),
  ]) {
    testWidgets('Pengaturan Keluar: id=$id sandi=$password', (tester) async {
      final storage = _Storage(id);
      final auth = _Auth();
      final devices = await _pump(
        tester,
        storage: storage,
        auth: auth,
        business: true,
      );
      await tester.ensureVisible(find.text('Keluar'));
      await tester.tap(find.text('Keluar'));
      await tester.pumpAndSettle();
      expect(find.text('Kata sandi Pemilik'), findsOneWidget);
      await _fillDialog(tester, password, 'Keluar');
      final success = password == 'benar';
      expect(storage.token, success ? isNull : 'token-uji');
      expect(storage.id, success ? isNull : id);
      expect(auth.exits, success ? 1 : 0);
      expect(devices.revokedId, success ? id : null);
      expect(devices.verifiedPassword, success);
      if (success && id == null) {
        expect(
          find.textContaining('Cabut juga perangkat ini dari daftar.'),
          findsOneWidget,
        );
      }
    });
  }

  testWidgets('Manajer bertoken tidak mendapat Keluar usaha', (tester) async {
    await _pump(
      tester,
      role: 'manager',
      storage: _Storage('existing'),
      business: true,
    );
    expect(find.text('Keluar'), findsNothing);
  });

  testWidgets('Keluar dari sesi email biasa tidak meminta kata sandi', (
    tester,
  ) async {
    final auth = _Auth();
    final devices = await _pump(tester, auth: auth, business: true);
    await tester.ensureVisible(find.text('Keluar'));
    await tester.tap(find.text('Keluar'));
    await tester.pumpAndSettle();
    expect(find.text('Yakin mau keluar?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Keluar'));
    await tester.pumpAndSettle();
    expect(auth.exits, 1);
    expect(devices.verifiedPassword, isFalse);
  });

  testWidgets('Owner sees registered devices and last use', (tester) async {
    await _pump(tester);
    expect(find.text('Kasir Depan'), findsOneWidget);
    expect(find.textContaining('10:35'), findsOneWidget);
  });

  testWidgets(
    'Jadikan perangkat ini kasir outlet menolak jika belum ada karyawan non-Pemilik (R1.b)',
    (tester) async {
      await _pump(
        tester,
        withRouter: true,
        team: const [
          TeamMember(
            employeeId: 'own',
            userId: 'pemilik-uji',
            name: 'Pemilik',
            role: 'owner',
            branchNames: ['Cabang Utama'],
            branchIds: ['store'],
            isActive: true,
            status: 'active',
            isInternal: false,
            hasAccount: true,
          ),
        ],
      );
      final cta = find.text('Jadikan perangkat ini kasir outlet');
      await tester.scrollUntilVisible(cta, 180);
      await tester.ensureVisible(cta);
      await tester.pumpAndSettle();
      await tester.tap(cta);
      await tester.pumpAndSettle();
      expect(find.text('Belum ada karyawan'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Tambah karyawan'));
      await tester.pumpAndSettle();
      expect(find.text('at /settings/karyawan'), findsOneWidget);
    },
  );

  testWidgets(
    'Jadikan perangkat ini kasir outlet membuka dialog di tempat tanpa /device-connect (T5)',
    (tester) async {
      await _pump(
        tester,
        withRouter: true,
        team: const [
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
      );
      final cta = find.text('Jadikan perangkat ini kasir outlet');
      await tester.scrollUntilVisible(cta, 180);
      await tester.ensureVisible(cta);
      await tester.pumpAndSettle();
      await tester.tap(cta);
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsOneWidget);
      expect(find.text('at /device-connect'), findsNothing);
      expect(
        find.widgetWithText(TextField, 'Kata sandi Pemilik'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'tombol kasir outlet disembunyikan saat perangkat sudah bertoken',
    (tester) async {
      await _pump(tester, storage: _Storage('dev-1'));
      expect(find.text('Jadikan perangkat ini kasir outlet'), findsNothing);
      expect(
        find.byTooltip('Jadikan perangkat ini kasir outlet'),
        findsNothing,
      );
    },
  );

  testWidgets('daftar dikelompokkan dan aksi bekerja di cabang lain', (
    tester,
  ) async {
    final service = _Devices();
    service.devices
      ..clear()
      ..addAll([
        RegisteredDevice.fromJson({
          'id': 'active-device',
          'name': 'Kasir Depan',
          'store_id': 'store',
          'store_name': 'Cabang Utama',
        }),
        RegisteredDevice.fromJson({
          'id': 'other-device',
          'name': 'Kasir Belakang',
          'store_id': 'outlet',
          'store_name': 'Cabang Kedua',
        }),
      ]);
    await _pump(tester, service: service, multiple: true);
    expect(find.textContaining('Daftar perangkat di cabang'), findsNothing);
    final registeredSection = find.byKey(
      const Key('registered-devices-section'),
    );
    final first = find
        .descendant(of: registeredSection, matching: find.text('Cabang Utama'))
        .first;
    final activeDevice = find.widgetWithText(ListTile, 'Kasir Depan');
    final second = find
        .descendant(of: registeredSection, matching: find.text('Cabang Kedua'))
        .first;
    final device = find.widgetWithText(ListTile, 'Kasir Belakang');
    expect(
      tester.getTopLeft(first).dy,
      lessThan(tester.getTopLeft(activeDevice).dy),
    );
    expect(
      tester.getTopLeft(activeDevice).dy,
      lessThan(tester.getTopLeft(second).dy),
    );
    expect(
      tester.getTopLeft(second).dy,
      lessThan(tester.getTopLeft(device).dy),
    );

    final menu = find.descendant(
      of: device,
      matching: find.byType(PopupMenuButton<String>),
    );
    await tester.ensureVisible(menu);
    await tester.pumpAndSettle();
    // U13: menu titik tiga hanya berisi "Cabut perangkat" (Buka blokir dihapus dari layar).
    await tester.tap(menu);
    await tester.pumpAndSettle();
    expect(find.text('Buka blokir'), findsNothing);
    await tester.tap(find.text('Cabut perangkat'));
    await tester.pumpAndSettle();
    await _fillDialog(tester, 'password', 'Cabut perangkat');

    expect(service.unlockedId, isNull);
    expect(service.revokedId, 'other-device');
    expect(device, findsNothing);
    expect(find.text('Kasir Depan'), findsOneWidget);
  });

  testWidgets('revoking a device removes it and shows the empty state', (
    tester,
  ) async {
    await _pump(tester);
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cabut perangkat'));
    await tester.pumpAndSettle();
    await _fillDialog(tester, 'password', 'Cabut perangkat');
    expect(find.text('Belum ada perangkat terdaftar.'), findsOneWidget);
  });

  testWidgets('failed Auth session delete warns the Owner on screen', (
    tester,
  ) async {
    await _pump(tester, sessionsDeleted: false);
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cabut perangkat'));
    await tester.pumpAndSettle();
    await _fillDialog(tester, 'password', 'Cabut perangkat');
    expect(find.textContaining('masih berlaku'), findsOneWidget);
  });

  testWidgets(
    'Owner di Perangkat ini dapat mengubah kunci otomatis dan pusat menyembunyikannya (C4)',
    (tester) async {
      await _pump(tester);
      expect(find.text('Laci perangkat ini'), findsNothing);
      expect(find.text('Kunci otomatis'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      await _pump(tester, thisDevice: true);
      await tester.tap(find.byType(DropdownButton<int>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('15 menit').last);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<DropdownButton<int>>(find.byType(DropdownButton<int>))
            .value,
        15,
      );
    },
  );

  testWidgets(
    'Manajer bertoken dapat mengganti laci dan melihat kunci otomatis Diatur Pemilik (C4)',
    (tester) async {
      const regA = Register(
        id: 'r1',
        storeId: 'store',
        code: 'KSR-01',
        name: 'Kasir Utama',
        isActive: true,
      );
      const regB = Register(
        id: 'r2',
        storeId: 'store',
        code: 'KSR-02',
        name: 'Kasir Express',
        isActive: true,
      );
      await _pump(
        tester,
        role: StoreRole.manager,
        thisDevice: true,
        storage: _Storage('dev-1'),
        registers: const [regA, regB],
        selectedRegister: regA,
      );

      expect(find.text('Laci perangkat ini'), findsOneWidget);
      expect(find.text('Kasir Utama'), findsOneWidget);
      expect(find.byType(DropdownButton<int>), findsNothing);
      expect(find.text('Diatur Pemilik'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('anchored-select-trigger')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kasir Express').last);
      await tester.pumpAndSettle();
      expect(find.text('Kasir Express'), findsOneWidget);
      // K3b: pilih laci memakai snackbar khusus, bukan alert perubahan outlet.
      expect(find.text('Laci perangkat ini: Kasir Express.'), findsOneWidget);
      expect(find.textContaining('Anda baru saja mengubah'), findsNothing);
    },
  );

  testWidgets(
    'K3b Pemilik di outlet: pilih laci menampilkan snackbar Laci perangkat ini, kunci otomatis menampilkan alert perubahan outlet',
    (tester) async {
      const regA = Register(
        id: 'r1',
        storeId: 'store',
        code: 'KSR-01',
        name: 'Kasir Utama',
        isActive: true,
      );
      const regB = Register(
        id: 'r2',
        storeId: 'store',
        code: 'KSR-02',
        name: 'Kasir Express',
        isActive: true,
      );
      await _pump(
        tester,
        role: StoreRole.owner,
        thisDevice: true,
        workspace: OwnerWorkspace.outlet,
        registers: const [regA, regB],
        selectedRegister: regA,
      );

      await tester.tap(find.byKey(const ValueKey('anchored-select-trigger')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kasir Express').last);
      await tester.pumpAndSettle();
      expect(find.text('Laci perangkat ini: Kasir Express.'), findsOneWidget);
      expect(find.textContaining('Anda baru saja mengubah'), findsNothing);

      ScaffoldMessenger.of(
        tester.element(find.byType(ThisDeviceSettingsScreen)),
      ).clearSnackBars();
      await tester.pumpAndSettle();

      await tester.tap(find.byType(DropdownButton<int>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('10 menit').last);
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Anda baru saja mengubah pengaturan perangkat ini di outlet Cabang Utama.',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Kasir di Perangkat ini melihat laci dan kunci otomatis baca-saja (C4)',
    (tester) async {
      const regA = Register(
        id: 'r1',
        storeId: 'store',
        code: 'KSR-01',
        name: 'Kasir Utama',
        isActive: true,
      );
      await _pump(
        tester,
        role: StoreRole.cashier,
        thisDevice: true,
        storage: _Storage('dev-1'),
        registers: const [regA],
        selectedRegister: regA,
      );

      expect(find.text('Diatur Manajer'), findsOneWidget);
      expect(find.text('Diatur Pemilik'), findsOneWidget);
      expect(find.byType(DropdownButton<int>), findsNothing);

      expect(
        find.byKey(const ValueKey('anchored-select-trigger')),
        findsNothing,
      );
      await tester.tap(find.text('Laci perangkat ini'));
      await tester.pumpAndSettle();
      expect(find.text('Pilih laci perangkat ini'), findsNothing);
    },
  );

  testWidgets('non-Owner does not see the device list or registration action', (
    tester,
  ) async {
    await _pump(tester, role: 'manager');
    expect(find.text('Kasir Depan'), findsNothing);
    expect(find.byTooltip('Jadikan perangkat ini kasir outlet'), findsNothing);
  });

  testWidgets('offline Owner cannot change registration', (tester) async {
    await _pump(tester, offline: true);
    final register = find.byKey(const Key('make-cashier-device-cta'));
    expect(tester.widget<OutlinedButton>(register).onPressed, isNull);
  });

  testWidgets(
    'F3-5 menampilkan filter Semua outlet / per outlet beserta jumlah, kartu rapi, dan hanya Cabut perangkat (U13)',
    (tester) async {
      final service = _Devices();
      service.devices
        ..clear()
        ..addAll([
          RegisteredDevice.fromJson({
            'id': 'dev-1',
            'name': 'Kasir Depan',
            'store_id': 'store',
            'store_name': 'Cabang Utama',
            'last_used_at': '2026-12-01T10:15:00Z',
          }),
          RegisteredDevice.fromJson({
            'id': 'dev-2',
            'name': 'Kasir Belakang',
            'store_id': 'outlet',
            'store_name': 'Cabang Kedua',
          }),
        ]);
      await _pump(tester, service: service, multiple: true);

      final outletFilter = find.byKey(const Key('device-outlet-filter'));
      expect(outletFilter, findsOneWidget);
      expect(find.text('Semua outlet (2)'), findsWidgets);
      expect(find.text('Outlet: Cabang Utama'), findsOneWidget);
      expect(find.text('Outlet: Cabang Kedua'), findsOneWidget);
      expect(find.textContaining('Terakhir dipakai'), findsOneWidget);
      expect(find.text('Belum pernah dipakai'), findsOneWidget);

      await tester.tap(outletFilter);
      await tester.pumpAndSettle();
      expect(find.text('Cabang Utama (1)').last, findsOneWidget);
      expect(find.text('Cabang Kedua (1)').last, findsOneWidget);
      await tester.tap(find.text('Cabang Kedua (1)').last);
      await tester.pumpAndSettle();

      expect(find.text('Kasir Belakang'), findsOneWidget);
      expect(find.text('Kasir Depan'), findsNothing);
    },
  );

  testWidgets(
    'F3-5 menampilkan state kosong per outlet dan state galat beserta muat ulang',
    (tester) async {
      final service = _Devices();
      await _pump(tester, service: service, multiple: true);

      final outletFilter = find.byKey(const Key('device-outlet-filter'));
      await tester.tap(outletFilter);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cabang Kedua (0)').last);
      await tester.pumpAndSettle();

      expect(
        find.text('Belum ada perangkat aktif di outlet ini.'),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentRoleProvider.overrideWithValue('owner'),
            currentUserIdProvider.overrideWithValue('pemilik-uji'),
            deviceTokenProvider.overrideWith((_) async => null),
            isOfflineProvider.overrideWithValue(false),
            registeredDevicesProvider.overrideWith(
              (_) => Future<List<RegisteredDevice>>.error(
                Exception('gagal memuat'),
              ),
            ),
            branchesProvider.overrideWith(() => _Branches()),
          ],
          child: const MaterialApp(home: DeviceSettingsScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Daftar perangkat tidak dapat dimuat.'), findsOneWidget);
      expect(find.text('Coba lagi'), findsOneWidget);
    },
  );
}
