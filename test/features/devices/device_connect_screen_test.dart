import 'dart:async';

import 'package:etoong/config/app_access.dart';
import 'package:etoong/features/devices/models/device_models.dart';
import 'package:etoong/features/devices/providers/device_connect_provider.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/devices/screens/device_connect_screen.dart';
import 'package:etoong/features/devices/services/device_service.dart';
import 'package:etoong/features/employees/models/team_member.dart';
import 'package:etoong/features/employees/services/employee_service.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/branch_provider.dart';
import 'package:etoong/providers/connectivity_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/workspace_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Branch _branch(String id, String name, {bool current = false}) => Branch(
  id: id,
  organizationId: 'org',
  organizationName: 'Usaha Uji',
  name: name,
  inventoryEnabled: true,
  isActive: true,
  role: 'owner',
  isCurrent: current,
  canManage: true,
);

class _Branches extends BranchesNotifier {
  _Branches(this.list);

  final List<Branch> list;
  String? switchedTo;

  @override
  Future<List<Branch>> build() async => [
    for (final branch in list)
      Branch(
        id: branch.id,
        organizationId: branch.organizationId,
        organizationName: branch.organizationName,
        name: branch.name,
        inventoryEnabled: branch.inventoryEnabled,
        isActive: branch.isActive,
        role: branch.role,
        isCurrent: switchedTo == null ? branch.isCurrent : branch.id == switchedTo,
        canManage: branch.canManage,
      ),
  ];

  @override
  Future<String?> switchBranch(String branchId) async {
    switchedTo = branchId;
    state = AsyncData(await build());
    return null;
  }
}

class _Devices implements DeviceService {
  _Devices(this.onRegister);

  final Future<RegisteredDevice> Function(String? name, String? password)
  onRegister;
  String? lastPassword;
  int calls = 0;

  @override
  Future<RegisteredDevice> registerDevice({String? name, String? password}) {
    calls += 1;
    lastPassword = password;
    return onRegister(name, password);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Auth extends AuthNotifier {
  bool signedOut = false;

  @override
  Future<void> signOut() async {
    signedOut = true;
  }
}

class _Employees implements EmployeeService {
  _Employees(this.byStore);

  final Map<String, List<TeamMember>> byStore;
  final List<String> checkedStores = [];

  @override
  Future<List<TeamMember>> listTeam(String storeId) async {
    checkedStores.add(storeId);
    return byStore[storeId] ?? const [];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

TeamMember _cashier(String storeId) => TeamMember(
  employeeId: 'emp-$storeId',
  userId: 'usr-$storeId',
  name: 'Kasir $storeId',
  role: 'cashier',
  branchNames: [storeId],
  branchIds: [storeId],
  isActive: true,
  status: 'active',
  isInternal: true,
  hasAccount: true,
);

class _Harness {
  _Harness({
    required this.devices,
    required this.auth,
    required this.employees,
    this.branches,
    this.offline = false,
  });

  final _Devices devices;
  final _Auth auth;
  final _Employees employees;
  final _Branches? branches;
  final bool offline;
}

Future<_Harness> _pump(
  WidgetTester tester, {
  required bool setup,
  required Future<RegisteredDevice> Function(String?, String?) onRegister,
  List<Branch>? branches,
  Map<String, List<TeamMember>>? teamByStore,
  AppAccessState accessState = AppAccessState.ready,
  OwnerWorkspace workspace = OwnerWorkspace.pusat,
  bool offline = false,
  bool pending = true,
  bool requirePassword = false,
}) async {
  tester.view.physicalSize = const Size(420, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final devices = _Devices(onRegister);
  final auth = _Auth();
  final branchList =
      branches ?? [_branch('store-1', 'Cabang Utama', current: true)];
  final branchesNotifier = _Branches(branchList);
  final employees = _Employees(
    teamByStore ?? {for (final b in branchList) b.id: [_cashier(b.id)]},
  );

  final router = GoRouter(
    initialLocation: '/device-connect',
    routes: [
      GoRoute(
        path: '/device-connect',
        builder: (_, _) => const DeviceConnectScreen(),
      ),
      for (final path in ['/home', '/setup-complete', '/device-login', '/settings/karyawan'])
        GoRoute(
          path: path,
          builder: (_, _) => Scaffold(body: Text('at $path')),
        ),
    ],
  );
  addTearDown(router.dispose);

  final container = ProviderContainer(
    overrides: [
      deviceServiceProvider.overrideWithValue(devices),
      authNotifierProvider.overrideWith(() => auth),
      branchesProvider.overrideWith(() => branchesNotifier),
      deviceTokenProvider.overrideWith((ref) async => null),
      isOfflineProvider.overrideWithValue(offline),
      appAccessProvider.overrideWith((ref) async => accessState),
      employeeServiceProvider.overrideWithValue(employees),
      currentUserIdProvider.overrideWithValue('pemilik-1'),
      currentRoleProvider.overrideWithValue('owner'),
      workspaceProvider.overrideWith(() => WorkspaceNotifier(workspace)),
    ],
  );
  addTearDown(container.dispose);
  if (pending) {
    container
        .read(deviceConnectProvider.notifier)
        .start(setup: setup, requirePassword: requirePassword);
  }

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return _Harness(
    devices: devices,
    auth: auth,
    employees: employees,
    branches: branchesNotifier,
    offline: offline,
  );
}

Future<RegisteredDevice> _success(String? name, String? password) async =>
    RegisteredDevice(id: 'device-1', name: name ?? 'Perangkat 1 · Usaha Uji');

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  testWidgets('jalur setup menyambung lalu berpindah ke masuk perangkat', (
    tester,
  ) async {
    final harness = await _pump(tester, setup: true, onRegister: _success);

    expect(harness.devices.calls, 1);
    expect(harness.devices.lastPassword, isNull);
    expect(harness.auth.signedOut, isTrue);
    expect(find.text('at /device-login'), findsOneWidget);
  });

  testWidgets('jalur Masuk tanpa penanda tidak menyambung sendiri', (
    tester,
  ) async {
    final harness = await _pump(
      tester,
      setup: false,
      pending: false,
      onRegister: _success,
    );

    expect(harness.devices.calls, 0);
    expect(find.text('at /home'), findsOneWidget);
  });

  testWidgets('requirePassword selalu meminta kata sandi Pemilik (R1.b)', (
    tester,
  ) async {
    final harness = await _pump(
      tester,
      setup: false,
      requirePassword: true,
      onRegister: _success,
    );

    expect(harness.devices.calls, 0);
    expect(find.byType(TextField), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'rahasia-pemilik');
    await tester.tap(find.widgetWithText(FilledButton, 'Jadikan kasir outlet'));
    await tester.pumpAndSettle();

    expect(harness.devices.calls, 1);
    expect(harness.devices.lastPassword, 'rahasia-pemilik');
    expect(harness.auth.signedOut, isTrue);
    expect(find.text('at /device-login'), findsOneWidget);
  });

  testWidgets('BUG-1 menyelesaikan sambung perangkat setelah rute diganti', (
    tester,
  ) async {
    final registration = Completer<RegisteredDevice>();
    final harness = await _pump(
      tester,
      setup: false,
      requirePassword: true,
      onRegister: (_, _) => registration.future,
    );
    final screen = find.byType(DeviceConnectScreen);
    final context = tester.element(screen);
    final router = GoRouter.of(context);
    final container = ProviderScope.containerOf(context);
    await tester.enterText(find.byType(TextField), 'sandi-uji');
    await tester.tap(find.widgetWithText(FilledButton, 'Jadikan kasir outlet'));
    await tester.pump();
    expect(harness.devices.calls, 1);
    router.go('/home');
    await tester.pumpAndSettle();
    expect(screen, findsNothing);

    registration.complete(await _success(null, null));
    await tester.pumpAndSettle();

    expect(container.read(deviceConnectProvider).pending, isFalse);
    expect(harness.auth.signedOut, isTrue);
    expect(find.text('at /device-login'), findsOneWidget);
  });

  testWidgets('Batal tidak keluar dari akun meski respons sambung menyusul', (
    tester,
  ) async {
    final registration = Completer<RegisteredDevice>();
    final harness = await _pump(
      tester,
      setup: false,
      requirePassword: true,
      onRegister: (_, _) => registration.future,
    );
    await tester.enterText(find.byType(TextField), 'sandi-uji');
    await tester.tap(find.widgetWithText(FilledButton, 'Jadikan kasir outlet'));
    await tester.pump();
    expect(harness.devices.calls, 1);
    await tester.tap(find.widgetWithText(TextButton, 'Batal'));
    await tester.pumpAndSettle();
    registration.complete(await _success(null, null));
    await tester.pumpAndSettle();

    expect(harness.auth.signedOut, isFalse);
    expect(find.text('at /home'), findsOneWidget);
  });

  testWidgets('lebih dari satu cabang menanyakan cabang perangkat', (
    tester,
  ) async {
    final harness = await _pump(
      tester,
      setup: false,
      onRegister: _success,
      branches: [
        _branch('store-1', 'Cabang Utama', current: true),
        _branch('store-2', 'Cabang Dua'),
      ],
    );

    expect(harness.devices.calls, 0);
    expect(find.text('Perangkat ini dipakai di cabang mana?'), findsOneWidget);
    expect(find.text('Pilih outlet'), findsOneWidget);
    expect(find.text('Cabang aktif sekarang'), findsNothing);
    final useBranchButton = find.widgetWithText(FilledButton, 'Pakai cabang ini');
    expect(tester.widget<FilledButton>(useBranchButton).onPressed, isNull);

    await tester.tap(find.byKey(const ValueKey('anchored-select-trigger')));
    await tester.pumpAndSettle();
    expect(find.text('Cabang Dua'), findsOneWidget);
    expect(find.text('Cabang aktif sekarang'), findsNothing);

    await tester.tap(find.text('Cabang Dua').last);
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(useBranchButton).onPressed, isNotNull);
    await tester.tap(useBranchButton);
    await tester.pumpAndSettle();

    expect(harness.branches?.switchedTo, 'store-2');
    expect(harness.devices.calls, 0);
  });

  testWidgets('di workspace outlet, cabang sedang dibuka terpilih awal tanpa label tambahan', (
    tester,
  ) async {
    await _pump(
      tester,
      setup: false,
      workspace: OwnerWorkspace.outlet,
      onRegister: _success,
      branches: [
        _branch('store-1', 'Cabang Utama', current: true),
        _branch('store-2', 'Cabang Dua'),
      ],
    );

    expect(find.text('Pilih outlet'), findsNothing);
    expect(find.text('Cabang Utama'), findsOneWidget);
    expect(find.text('Cabang aktif sekarang'), findsNothing);
    final useBranchButton = find.widgetWithText(FilledButton, 'Pakai cabang ini');
    expect(tester.widget<FilledButton>(useBranchButton).onPressed, isNotNull);
  });

  testWidgets('galat kata sandi menampilkan isian kata sandi', (tester) async {
    final harness = await _pump(
      tester,
      setup: false,
      onRegister: (name, password) async {
        if (password == null) {
          throw const PostgrestException(
            message: 'Masuk ulang dengan kata sandi',
            code: '42501',
          );
        }
        return RegisteredDevice(id: 'device-1', name: 'Perangkat 1');
      },
    );

    expect(
      find.textContaining('Masuk ulang dengan kata sandi'),
      findsOneWidget,
    );
    await tester.enterText(find.byType(TextField), 'rahasia');
    await tester.tap(find.text('Coba lagi'));
    await tester.pumpAndSettle();

    expect(harness.devices.lastPassword, 'rahasia');
    expect(find.text('at /device-login'), findsOneWidget);
  });

  testWidgets('batas percobaan menampilkan waktu tunggu', (tester) async {
    await _pump(
      tester,
      setup: false,
      onRegister: (name, password) async => throw const PostgrestException(
        message: 'Terlalu banyak aksi perangkat',
        code: '53400',
        details: '120',
      ),
    );

    expect(find.textContaining('Coba lagi dalam 2 menit'), findsOneWidget);
  });

  testWidgets('offline meminta sambung internet dan tetap bisa dilewati', (
    tester,
  ) async {
    final harness = await _pump(
      tester,
      setup: false,
      offline: true,
      onRegister: _success,
    );

    expect(harness.devices.calls, 0);
    expect(
      find.text('Sambungkan internet untuk menghubungkan perangkat ini.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();
    expect(find.text('at /home'), findsOneWidget);
  });

  testWidgets('galat lain memakai pesan aman dan punya jalan keluar', (
    tester,
  ) async {
    await _pump(
      tester,
      setup: true,
      onRegister: (name, password) async =>
          throw const PostgrestException(message: 'boom', code: 'XX000'),
    );

    expect(find.text('Terjadi kesalahan. Coba lagi.'), findsOneWidget);
    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();
    expect(find.text('at /setup-complete'), findsOneWidget);
  });

  testWidgets('cabang aktif punya Kasir, cabang terpilih kosong -> dialog Belum ada karyawan dan tidak mendaftar (C2)', (
    tester,
  ) async {
    final branches = [
      _branch('store-1', 'Cabang Utama', current: true),
      _branch('store-2', 'Cabang Kosong'),
    ];
    final harness = await _pump(
      tester,
      setup: false,
      requirePassword: true,
      accessState: AppAccessState.needsDeviceConnect,
      branches: branches,
      teamByStore: {
        'store-1': [_cashier('store-1')],
        'store-2': const [],
      },
      onRegister: _success,
    );

    await tester.tap(find.byKey(const ValueKey('anchored-select-trigger')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cabang Kosong').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pakai cabang ini'));
    await tester.pumpAndSettle();

    // Setelah switchBranch ke store-2, cabang terpilih tidak punya karyawan.
    await tester.enterText(find.byType(TextField), 'rahasia-pemilik');
    await tester.tap(find.widgetWithText(FilledButton, 'Jadikan kasir outlet'));
    await tester.pumpAndSettle();

    expect(find.text('Belum ada karyawan'), findsOneWidget);
    expect(harness.devices.calls, 0);
  });
}
