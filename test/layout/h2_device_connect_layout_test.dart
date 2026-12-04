import 'dart:async';

import 'package:etoong/config/app_access.dart';
import 'package:etoong/config/app_theme.dart';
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
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Branch _branch(String id, String name, {bool current = false}) => Branch(
  id: id,
  organizationId: 'org',
  organizationName: 'Usaha dengan Nama Panjang',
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

  @override
  Future<List<Branch>> build() async => list;
}

class _Devices implements DeviceService {
  _Devices(this.onRegister);

  final Future<RegisteredDevice> Function(String?, String?) onRegister;

  @override
  Future<RegisteredDevice> registerDevice({String? name, String? password}) =>
      onRegister(name, password);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _UnusedAuth extends AuthNotifier {
  @override
  Future<void> signOut() async {}
}

class _Employees implements EmployeeService {
  @override
  Future<List<TeamMember>> listTeam(String storeId) async => const [
    TeamMember(
      employeeId: 'emp-1',
      userId: 'usr-1',
      name: 'Kasir Uji',
      role: 'cashier',
      branchNames: ['Cabang Utama'],
      branchIds: ['store-1'],
      isActive: true,
      status: 'active',
      isInternal: true,
      hasAccount: true,
    ),
  ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void _target(WidgetTester tester, Finder finder) {
  final size = tester.getSize(finder);
  expect(size.width, greaterThanOrEqualTo(48), reason: finder.toString());
  expect(size.height, greaterThanOrEqualTo(48), reason: finder.toString());
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  for (final size in const [
    Size(360, 800),
    Size(393, 851),
    Size(800, 360),
    Size(800, 1280),
    Size(1024, 720),
    Size(1280, 800),
  ]) {
    for (final scale in [1.0, 1.5, 2.0]) {
      testWidgets('H2 ${size.width}x${size.height} skala $scale', (
        tester,
      ) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        Future<void> tapVisible(Finder finder) async {
          await tester.ensureVisible(finder);
          await tester.pump();
          await tester.tap(finder);
          await tester.pumpAndSettle();
        }

        Future<void> pump({
          required Future<RegisteredDevice> Function(String?, String?)
          onRegister,
          List<Branch>? branches,
          bool offline = false,
          bool setup = false,
          bool settle = true,
        }) async {
          final router = GoRouter(
            initialLocation: '/device-connect',
            routes: [
              GoRoute(
                path: '/device-connect',
                builder: (_, _) => const DeviceConnectScreen(),
              ),
              for (final path in ['/home', '/setup-complete'])
                GoRoute(
                  path: path,
                  builder: (_, _) => Scaffold(body: Text('at $path')),
                ),
            ],
          );
          addTearDown(router.dispose);

          final container = ProviderContainer(
            overrides: [
              authNotifierProvider.overrideWith(_UnusedAuth.new),
              currentUserIdProvider.overrideWithValue('pemilik-uji'),
              appAccessProvider.overrideWith(
                (ref) async => AppAccessState.ready,
              ),
              deviceServiceProvider.overrideWithValue(_Devices(onRegister)),
              employeeServiceProvider.overrideWithValue(_Employees()),
              branchesProvider.overrideWith(
                () => _Branches(
                  branches ??
                      [_branch('store-1', 'Cabang Utama', current: true)],
                ),
              ),
              deviceTokenProvider.overrideWith((ref) async => null),
              isOfflineProvider.overrideWithValue(offline),
            ],
          );
          addTearDown(container.dispose);
          container.read(deviceConnectProvider.notifier).start(setup: setup);

          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: MaterialApp.router(
                routerConfig: router,
                theme: AppTheme.lightTheme,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!,
                ),
              ),
            ),
          );
          if (settle) await tester.pumpAndSettle();
        }

        // Menghubungkan: tombol lewati tetap ada selama menunggu server.
        final pending = Completer<RegisteredDevice>();
        await pump(onRegister: (_, _) => pending.future, settle: false);
        await tester.pump();
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        expect(
          find.text('Menghubungkan perangkat ini ke Cabang Utama...'),
          findsOneWidget,
        );
        _target(
          tester,
          find.widgetWithText(TextButton, 'Batal'),
        );
        expect(
          find.text('Bila HP ini dipakai untuk memantau semua outlet, tekan Batal.'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull, reason: 'menghubungkan');
        await tapVisible(find.text('Batal'));
        expect(find.text('at /home'), findsOneWidget);

        // Pilih cabang: dropdown menempel inline dan tombol pakai cabang.
        await pump(
          onRegister: (_, _) async =>
              throw const PostgrestException(message: 'x', code: 'XX000'),
          branches: [
            _branch('store-1', 'Cabang Utama', current: true),
            _branch('store-2', 'Cabang dengan Nama Sangat Panjang'),
          ],
        );
        expect(
          find.text('Perangkat ini dipakai di cabang mana?'),
          findsOneWidget,
        );
        final branchSelect = find.byKey(
          const ValueKey('anchored-select-trigger'),
        );
        _target(tester, branchSelect);
        _target(tester, find.widgetWithText(FilledButton, 'Pakai cabang ini'));
        expect(tester.takeException(), isNull, reason: 'pertanyaan cabang');
        await tapVisible(branchSelect);
        expect(find.byType(MenuItemButton), findsNWidgets(2));
        expect(tester.takeException(), isNull, reason: 'dropdown cabang');
        await tester.tapAt(const Offset(4, 4));
        await tester.pumpAndSettle();
        await tapVisible(find.text('Batal'));
        expect(find.text('at /home'), findsOneWidget);

        // Kata sandi: galat 42501 membuka isian kata sandi.
        await pump(
          onRegister: (_, password) async => throw const PostgrestException(
            message: 'Masuk ulang dengan kata sandi',
            code: '42501',
          ),
        );
        expect(find.byType(TextField), findsOneWidget);
        _target(tester, find.widgetWithText(FilledButton, 'Coba lagi'));
        _target(
          tester,
          find.widgetWithText(TextButton, 'Batal'),
        );
        expect(tester.takeException(), isNull, reason: 'kata sandi');

        // Galat lain dan offline: pesan + coba lagi + lewati.
        await pump(
          onRegister: (_, _) async =>
              throw const PostgrestException(message: 'boom', code: 'XX000'),
          setup: true,
        );
        expect(find.text('Terjadi kesalahan. Coba lagi.'), findsOneWidget);
        _target(tester, find.widgetWithText(FilledButton, 'Coba lagi'));
        expect(tester.takeException(), isNull, reason: 'galat lain');

        await pump(
          onRegister: (_, _) async =>
              throw const PostgrestException(message: 'boom', code: 'XX000'),
          offline: true,
        );
        expect(
          find.text('Sambungkan internet untuk menghubungkan perangkat ini.'),
          findsOneWidget,
        );
        _target(
          tester,
          find.widgetWithText(TextButton, 'Batal'),
        );
        expect(tester.takeException(), isNull, reason: 'offline');
      });
    }
  }
}
