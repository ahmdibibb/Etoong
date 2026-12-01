import 'dart:async';

import 'package:etoong/features/devices/models/device_models.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/devices/screens/device_login_screen.dart';
import 'package:etoong/features/devices/services/device_service.dart';
import 'package:etoong/features/devices/services/device_storage.dart';
import 'package:etoong/features/employees/models/team_member.dart';
import 'package:etoong/features/employees/providers/team_providers.dart';
import 'package:etoong/features/employees/services/employee_service.dart';
import 'package:etoong/features/pin/widgets/pin_pad.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/providers/connectivity_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RejectedLogin implements DeviceService {
  _RejectedLogin([this.status = 401]);

  final int status;
  @override
  Future<void> login({
    required String token,
    required String employeeId,
    required String pin,
  }) async => throw DeviceApiException(status, retryAfter: 120);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _PendingLogin extends _RejectedLogin {
  final attempt = Completer<void>();
  final submitted = <String>[];

  @override
  Future<void> login({
    required String token,
    required String employeeId,
    required String pin,
  }) {
    submitted.add('$employeeId:$pin');
    return attempt.future;
  }
}

class _Roster extends _RejectedLogin implements EmployeeService {
  final employees = <DeviceEmployee>[];

  @override
  Future<DeviceRoster> fetchRoster(String token) async =>
      (storeId: 'cabang', employees: [...employees]);

  @override
  Future<List<TeamMember>> listTeam(String storeId) async => [];

  @override
  Future<void> createEmployee({
    required String storeId,
    required String employeeId,
    required String fullName,
    required String role,
    required String? initialPin,
    required String actorPin,
    required List<String> branchIds,
    String? position,
    String? phone,
    String? employeeNumber,
    String? contactEmail,
  }) async {
    employees.add(
      DeviceEmployee(employeeId: employeeId, name: fullName, locked: false),
    );
  }
}

class _Settings extends SettingsNotifier {
  @override
  SettingsState build() => SettingsState.initial().copyWith(storeId: 'cabang');
}

Future<void> _pump(
  WidgetTester tester,
  List<DeviceEmployee> employees, {
  DeviceService? service,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        deviceTokenProvider.overrideWith((_) async => 'stored-token'),
        isOfflineProvider.overrideWithValue(false),
        deviceServiceProvider.overrideWithValue(service ?? _RejectedLogin()),
        deviceRosterProvider.overrideWith((ref) async {
          await ref.watch(deviceTokenProvider.future);
          return (storeId: null, employees: employees);
        }),
      ],
      child: const MaterialApp(home: DeviceLoginScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _choose(
  WidgetTester tester,
  String name, {
  String current = 'Pilih Karyawan',
}) async {
  await tester.tap(find.widgetWithText(OutlinedButton, current));
  await tester.pumpAndSettle();
  final item = find.widgetWithText(MenuItemButton, name);
  await tester.ensureVisible(item);
  await tester.tap(item);
  await tester.pumpAndSettle();
}

class _MemoryDeviceStorage implements DeviceStorage {
  String? token = 'token-outlet';

  @override
  Future<void> clearToken() async => token = null;

  @override
  Future<String?> readToken() async => token;

  @override
  Future<String?> readLastEmployee() async => null;

  @override
  Future<void> saveLastEmployee(String? id, {String? name}) async {}

  @override
  Future<List<String>?> readBranchLabel() async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final branch in ['Laut istimewa', '', null]) {
    testWidgets('identitas PIN dari label cabang: $branch', (tester) async {
      SharedPreferences.setMockInitialValues({
        if (branch != null)
          'device_branch_label': ['id', 'Laut Meriah', branch],
      });
      await _pump(tester, const [
        DeviceEmployee(employeeId: '1', name: 'Nina', locked: false),
      ]);
      final hasBranch = branch != null && branch.isNotEmpty;
      expect(find.text('Laut Meriah'), findsNothing);
      expect(find.text('Cabang'), hasBranch ? findsOneWidget : findsNothing);
      expect(find.text(hasBranch ? branch : 'Etoong'), findsOneWidget);
    });
  }

  testWidgets(
    'masuk offline tetap menampilkan form saat daftar belum tersimpan',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          retry: (_, _) => null,
          overrides: [
            isOfflineProvider.overrideWithValue(true),
            deviceRosterProvider.overrideWith(
              (_) async => throw const DeviceApiException(503),
            ),
          ],
          child: const MaterialApp(home: DeviceLoginScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.widgetWithText(OutlinedButton, 'Pilih Karyawan'),
        findsOneWidget,
      );
      expect(tester.widget<PinPad>(find.byType(PinPad)).enabled, isFalse);
      expect(
        find.text('Sambungkan perangkat ke internet untuk masuk.'),
        findsOneWidget,
      );
    },
  );

  testWidgets('daftar terbuka di bawah field dan bukan dialog', (tester) async {
    await _pump(tester, const [
      DeviceEmployee(employeeId: '1', name: 'Nina', locked: false),
      DeviceEmployee(employeeId: '2', name: 'Budi', locked: true),
    ]);
    final field = find.widgetWithText(OutlinedButton, 'Pilih Karyawan');
    await tester.tap(field);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(
      tester.getTopLeft(find.byType(TextField)).dy,
      greaterThanOrEqualTo(tester.getBottomLeft(field).dy),
    );
    await tester.enterText(find.byType(TextField), 'Budi');
    await tester.pumpAndSettle();
    expect(find.text('Nina'), findsNothing);
    await tester.tap(find.widgetWithText(MenuItemButton, 'Budi'));
    await tester.pumpAndSettle();
    expect(find.text('Terkunci'), findsOneWidget);
    expect(tester.widget<PinPad>(find.byType(PinPad)).enabled, isFalse);
  });

  testWidgets('batas percobaan PIN tidak menampilkan hitung mundur', (
    tester,
  ) async {
    await _pump(tester, const [
      DeviceEmployee(employeeId: 'user', name: 'Nina', locked: false),
    ], service: _RejectedLogin(429));
    await _choose(tester, 'Nina');
    tester.widget<PinPad>(find.byType(PinPad)).onPinSubmitted('123456');
    await tester.pumpAndSettle();
    expect(
      find.text('Terkunci. Coba lagi beberapa saat lagi.'),
      findsOneWidget,
    );
    expect(find.textContaining('menit'), findsNothing);
  });

  testWidgets('tambah karyawan lalu kembali: daftar memuat nama baru', (
    tester,
  ) async {
    final roster = _Roster();
    final showLogin = ValueNotifier(true);
    addTearDown(showLogin.dispose);
    final container = ProviderContainer(
      overrides: [
        deviceTokenProvider.overrideWith((_) async => 'stored-token'),
        isOfflineProvider.overrideWithValue(false),
        deviceServiceProvider.overrideWithValue(roster),
        employeeServiceProvider.overrideWithValue(roster),
        settingsProvider.overrideWith(_Settings.new),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: ValueListenableBuilder<bool>(
            valueListenable: showLogin,
            builder: (_, show, _) =>
                show ? const DeviceLoginScreen() : const SizedBox.shrink(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    showLogin.value = false;
    await tester.pumpAndSettle();
    await container
        .read(teamListProvider.notifier)
        .createEmployee(
          employeeId: 'baru',
          fullName: 'Sari Baru',
          role: 'cashier',
          initialPin: null,
          actorPin: '123456',
          branchIds: ['cabang'],
        );
    showLogin.value = true;
    await tester.pumpAndSettle();
    expect(
      container
          .read(deviceRosterProvider)
          .requireValue
          .employees
          .map((e) => e.name),
      contains('Sari Baru'),
    );
    await _choose(tester, 'Sari Baru');
  });

  testWidgets('masuk memakai satu pemilih dan PIN pad tanpa jalur email', (
    tester,
  ) async {
    await _pump(tester, const [
      DeviceEmployee(employeeId: 'user', name: 'Nina', locked: false),
    ]);
    expect(find.text('Pilih Karyawan'), findsOneWidget);
    expect(find.byType(PinPad), findsOneWidget);
    expect(find.text('Masuk dengan email'), findsNothing);
    expect(find.text('Pilih nama lain'), findsNothing);
  });

  testWidgets('digit keenam langsung mengirim PIN', (tester) async {
    await _pump(tester, const [
      DeviceEmployee(employeeId: 'user', name: 'Nina', locked: false),
    ]);
    await _choose(tester, 'Nina');
    for (final digit in '123456'.split('')) {
      await tester.ensureVisible(find.text(digit));
      await tester.tap(find.text(digit));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(
      find.text('PIN atau akun tidak dapat diverifikasi.'),
      findsOneWidget,
    );
  });

  testWidgets(
    'input cepat tidak mengirim PIN dua kali dan menyimpan ID saat sukses',
    (tester) async {
      final service = _PendingLogin();
      await _pump(tester, const [
        DeviceEmployee(employeeId: 'user', name: 'Nina', locked: false),
      ], service: service);
      await _choose(tester, 'Nina');
      for (final digit in '123456'.split('')) {
        await tester.ensureVisible(find.text(digit));
        await tester.tap(find.text(digit));
      }
      for (var i = 0; i < 6; i++) {
        await tester.tap(find.text('6'));
      }
      await tester.pump();
      expect(service.submitted, ['user:123456']);
      service.attempt.complete();
      await tester.pumpAndSettle();
      expect(await DeviceStorage().readLastEmployee(), 'user');
    },
  );

  testWidgets('PIN bawaan hanya tampil setelah memilih pemilik PIN bawaan', (
    tester,
  ) async {
    await _pump(tester, [
      DeviceEmployee.fromJson({
        'employee_id': '1',
        'name': 'Nina',
        'pin_is_default': true,
      }),
      DeviceEmployee.fromJson({
        'employee_id': '2',
        'name': 'Budi',
        'pin_is_default': false,
      }),
    ]);
    expect(find.text('PIN awal: 123456'), findsNothing);
    await _choose(tester, 'Nina');
    expect(find.text('PIN awal: 123456'), findsOneWidget);
    await _choose(tester, 'Budi', current: 'Nina');
    expect(find.text('PIN awal: 123456'), findsNothing);
  });

  testWidgets('daftar kosong menawarkan muat ulang tanpa email', (
    tester,
  ) async {
    await _pump(tester, []);
    expect(find.text('Belum ada karyawan di cabang ini.'), findsOneWidget);
    expect(find.text('Muat ulang'), findsOneWidget);
    expect(find.text('Masuk dengan email'), findsNothing);
  });

  testWidgets('locked account is labelled without showing an active keypad', (
    tester,
  ) async {
    await DeviceStorage().saveLastEmployee('user');
    await _pump(tester, const [
      DeviceEmployee(employeeId: 'user', name: 'Nina', locked: true),
    ]);
    expect(
      find.text('Terkunci. Coba lagi beberapa saat lagi.'),
      findsOneWidget,
    );
    expect(tester.widget<PinPad>(find.byType(PinPad)).enabled, isFalse);
  });

  testWidgets('PIN aktif kembali setelah server mengonfirmasi kunci berakhir', (
    tester,
  ) async {
    await DeviceStorage().saveLastEmployee('user');
    final deadline = DateTime.now().add(const Duration(seconds: 3));
    var loads = 0;
    var expiryLoads = 0;
    final refreshed = Completer<void>();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          isOfflineProvider.overrideWithValue(false),
          deviceRosterProvider.overrideWith((_) async {
            loads++;
            if (!DateTime.now().isBefore(deadline) && ++expiryLoads > 1) {
              await refreshed.future;
              return (
                storeId: null,
                employees: const [
                  DeviceEmployee(
                    employeeId: 'user',
                    name: 'Nina',
                    locked: false,
                  ),
                ],
              );
            }
            return (
              storeId: null,
              employees: [
                DeviceEmployee.fromJson({
                  'employee_id': 'user',
                  'name': 'Nina',
                  'locked': true,
                  'locked_until': deadline.toUtc().toIso8601String(),
                }),
              ],
            );
          }),
        ],
        child: const MaterialApp(home: DeviceLoginScreen()),
      ),
    );
    await tester.pumpAndSettle();
    final beforeExpiry = loads;
    final keypad = find.byType(PinPad);
    final countdown = find.textContaining('Terkunci. Coba lagi dalam 00:');
    expect(countdown, findsOneWidget);
    final firstLabel = tester.widget<Text>(countdown).data;
    expect(tester.widget<PinPad>(keypad).enabled, isFalse);

    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 1100)),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(tester.widget<Text>(countdown).data, isNot(firstLabel));
    await tester.runAsync(() async {
      final remaining = deadline
          .add(const Duration(milliseconds: 30))
          .difference(DateTime.now());
      if (remaining > Duration.zero) await Future<void>.delayed(remaining);
    });
    await tester.pump(const Duration(seconds: 2));
    expect(loads, beforeExpiry + 1);
    expect(tester.widget<PinPad>(keypad).enabled, isFalse);
    expect(
      find.text('Terkunci. Coba lagi beberapa saat lagi.'),
      findsOneWidget,
    );

    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5100)),
    );
    await tester.pump(const Duration(seconds: 5));
    expect(loads, beforeExpiry + 2);
    expect(tester.widget<PinPad>(keypad).enabled, isFalse);
    refreshed.complete();
    await tester.pumpAndSettle();
    expect(find.textContaining('Terkunci.'), findsNothing);
    expect(tester.widget<PinPad>(keypad).enabled, isTrue);
    expect(loads, beforeExpiry + 2);
  });

  testWidgets('rejected PIN keeps the registered device and shows a retry', (
    tester,
  ) async {
    await _pump(tester, const [
      DeviceEmployee(employeeId: 'user', name: 'Nina', locked: false),
    ]);
    await _choose(tester, 'Nina');
    final context = tester.element(find.byType(DeviceLoginScreen));
    final container = ProviderScope.containerOf(context);
    tester.widget<PinPad>(find.byType(PinPad)).onPinSubmitted('123456');
    await tester.pumpAndSettle();
    expect(container.read(deviceTokenProvider).value, 'stored-token');
    expect(
      find.text('PIN atau akun tidak dapat diverifikasi.'),
      findsOneWidget,
    );
  });

  testWidgets('pilihan terakhir dipulihkan hanya bila masih ada di roster', (
    tester,
  ) async {
    final storage = DeviceStorage();
    await storage.saveLastEmployee('tersimpan');
    await _pump(tester, const [
      DeviceEmployee(employeeId: 'tersimpan', name: 'Nina', locked: false),
    ]);
    expect(find.widgetWithText(OutlinedButton, 'Nina'), findsOneWidget);
    expect(tester.widget<PinPad>(find.byType(PinPad)).enabled, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
    await _pump(tester, const [
      DeviceEmployee(employeeId: 'lain', name: 'Sari', locked: false),
    ]);
    expect(find.text('Pilih Karyawan'), findsOneWidget);
    expect(await storage.readLastEmployee(), isNull);
  });

  testWidgets('Pemilik dapat melepas perangkat saat roster kosong atau aktif (R1.c)', (
    tester,
  ) async {
    Future<_MemoryDeviceStorage> pumpWithRouter(
      List<DeviceEmployee> roster,
    ) async {
      final storage = _MemoryDeviceStorage();
      final router = GoRouter(
        initialLocation: '/device-login',
        routes: [
          GoRoute(
            path: '/device-login',
            builder: (_, _) => const DeviceLoginScreen(),
          ),
          GoRoute(
            path: '/login',
            builder: (_, _) => const Scaffold(body: Text('at /login')),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isOfflineProvider.overrideWithValue(false),
            deviceStorageProvider.overrideWithValue(storage),
            deviceTokenProvider.overrideWith((_) async => storage.token),
            deviceRosterProvider.overrideWith(
              (_) async => (storeId: null, employees: roster),
            ),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      return storage;
    }

    final storage = await pumpWithRouter(const []);
    expect(find.text('Apakah Anda Pemilik? Lepas perangkat'), findsOneWidget);
    await tester.tap(find.text('Apakah Anda Pemilik? Lepas perangkat'));
    await tester.pumpAndSettle();
    expect(find.text('Lepas perangkat ini?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Lepas & masuk email'));
    await tester.pumpAndSettle();
    expect(find.text('at /login'), findsOneWidget);
    expect(storage.token, isNull);
  });
}
