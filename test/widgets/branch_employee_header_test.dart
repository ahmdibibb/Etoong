import 'dart:async';

import 'package:etoong/config/app_access.dart';
import 'package:etoong/config/app_router.dart';
import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/devices/models/device_models.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/lock/providers/lock_provider.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/workspace_provider.dart';
import 'package:etoong/widgets/branch_employee_header.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../support/main_navigation_fixtures.dart';

Future<(ProviderContainer, GoRouter)> _pump(
  WidgetTester tester,
  List<Override> overrides, {
  String location = '/settings',
  bool settle = true,
}) async {
  final container = ProviderContainer.test(
    retry: (_, _) => null,
    overrides: [
      ...overrides,
      appAccessProvider.overrideWith((_) => AppAccessState.ready),
    ],
  );
  final router = container.read(routerProvider);
  addTearDown(router.dispose);
  router.go(location);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        theme: AppTheme.lightTheme,
        routerConfig: router,
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump(const Duration(milliseconds: 250));
  }
  return (container, router);
}

Finder _headerText(String value) => find.descendant(
  of: find.byType(BranchEmployeeHeader),
  matching: find.text(value),
);

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  testWidgets('cabang aktif dan karyawan; nama cabang membuka Cabang (manajer)', (
    tester,
  ) async {
    final (_, router) = await _pump(
      tester,
      mainNavigationOverrides(
        role: StoreRole.manager,
        branches: navigationBranches(canManage: true),
      ),
    );
    expect(_headerText(outletName), findsOneWidget);
    expect(_headerText(employeeName), findsOneWidget);
    expect(_headerText('·'), findsOneWidget);
    expect(_headerText('Nama dari pengaturan'), findsNothing);
    await tester.tap(_headerText(outletName));
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/branches');
    expect(find.text('Buat cabang'), findsOneWidget);
    expect(find.byType(BranchEmployeeHeader), findsOneWidget);
  });

  testWidgets('tombol cabang bisa dibuka dengan keyboard (manajer)', (tester) async {
    final (_, router) = await _pump(
      tester,
      mainNavigationOverrides(
        role: StoreRole.manager,
        branches: navigationBranches(canManage: true),
      ),
    );
    // Pada viewport uji 800x600 (tablet), menu samping permanen mendahului
    // header dalam urutan fokus; Tab hingga tombol cabang menerima fokus.
    final branchButton = find.widgetWithText(TextButton, outletName);
    final branchTextElement = tester.element(
      find.descendant(of: branchButton, matching: find.text(outletName)),
    );
    var focusedBranch = false;
    for (var i = 0; i < 40; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      if (Focus.of(branchTextElement).hasFocus) {
        focusedBranch = true;
        break;
      }
    }
    expect(focusedBranch, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/branches');
  });

  testWidgets('header Pemilik menampilkan Ringkasan Usaha di pusat dan label outlet tanpa tombol ganda (R2.f, U4)', (
    tester,
  ) async {
    final (container, _) = await _pump(tester, mainNavigationOverrides());
    expect(_headerText('Ringkasan Usaha · $employeeName'), findsOneWidget);
    expect(find.text('Ringkasan Usaha'), findsNothing);

    container.read(workspaceProvider.notifier).enterOutlet();
    await tester.pumpAndSettle();
    expect(_headerText('Outlet $outletName · $employeeName'), findsOneWidget);
    // U4 (F1-3b): tombol kembali ke Ringkasan Usaha dipindah ke OwnerOutletBanner.
    expect(find.widgetWithText(TextButton, 'Ringkasan Usaha'), findsNothing);
  });

  for (final (storeName, userName) in [
    ('Nama dari pengaturan', ''),
    ('', employeeName),
    ('', ''),
  ]) {
    testWidgets(
      'nama kosong tidak meninggalkan titik ($storeName, $userName)',
      (tester) async {
        await _pump(
          tester,
          mainNavigationOverrides(
            role: StoreRole.manager,
            branches: const [],
            settingsName: storeName,
            userName: userName,
          ),
        );
        if (storeName.isNotEmpty) {
          expect(_headerText(storeName), findsOneWidget);
        }
        if (userName.isNotEmpty) expect(_headerText(userName), findsOneWidget);
        expect(_headerText('·'), findsNothing);
        expect(
          find.descendant(
            of: find.byType(BranchEmployeeHeader),
            matching: find.byTooltip('Kunci layar'),
          ),
          findsOneWidget,
        );
      },
    );
  }

  for (final (role, paired) in [
    (StoreRole.manager, true),
    (StoreRole.cashier, false),
  ]) {
    testWidgets('nama cabang bukan tombol ($role, bertoken $paired)', (
      tester,
    ) async {
      final (_, router) = await _pump(
        tester,
        mainNavigationOverrides(
          role: role,
          branches: navigationBranches(canManage: role == StoreRole.manager),
          loadToken: (_) => paired ? 'token-uji' : null,
        ),
      );
      expect(find.widgetWithText(TextButton, outletName), findsNothing);
      await tester.tap(_headerText(outletName));
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/settings');
    });
  }

  for (final mode in ['token-uji', null]) {
    testWidgets('pemilik di mode kasir tetap membuka Cabang; saat token tertunda tetap di pusat (token $mode)', (
      tester,
    ) async {
      final pending = Completer<String?>();
      final (_, router) = await _pump(
        tester,
        [
          ...mainNavigationOverrides(
            role: StoreRole.owner,
            loadToken: (_) => mode ?? pending.future,
          ),
          if (mode != null)
            deviceRosterProvider.overrideWith(
              (_) async => (storeId: 'outlet', employees: <DeviceEmployee>[]),
            ),
        ],
        settle: false,
      );
      await tester.pumpAndSettle();
      expect(find.text('Bukan cabang perangkat'), findsNothing);
      if (mode != null) {
        expect(find.widgetWithText(TextButton, outletName), findsOneWidget);
        await tester.tap(_headerText(outletName));
        await tester.pumpAndSettle();
        expect(router.routeInformationProvider.value.uri.path, '/branches');
        expect(find.text('Buat cabang'), findsOneWidget);
      } else {
        expect(_headerText('Ringkasan Usaha · $employeeName'), findsOneWidget);
      }
    });
  }

  testWidgets('penanda Bukan cabang perangkat hanya muncul bila cabang aktif beda dengan perangkat', (
    tester,
  ) async {
    await _pump(tester, [
      ...mainNavigationOverrides(
        role: StoreRole.owner,
        loadToken: (_) => 'token-uji',
      ),
      deviceRosterProvider.overrideWith(
        (_) async => (storeId: 'outlet-b', employees: <DeviceEmployee>[]),
      ),
    ]);
    expect(find.text('Bukan cabang perangkat'), findsOneWidget);

    await _pump(tester, [
      ...mainNavigationOverrides(
        role: StoreRole.owner,
        loadToken: (_) => 'token-uji',
      ),
      deviceRosterProvider.overrideWith(
        (_) async => (storeId: 'outlet', employees: <DeviceEmployee>[]),
      ),
    ]);
    expect(find.text('Bukan cabang perangkat'), findsNothing);

    await _pump(tester, [
      ...mainNavigationOverrides(
        role: StoreRole.owner,
        loadToken: (_) => null,
      ),
    ]);
    expect(find.text('Bukan cabang perangkat'), findsNothing);
  });

  for (final offline in [false, true]) {
    testWidgets('gembok hanya mengunci saat online (offline $offline)', (
      tester,
    ) async {
      final (container, _) = await _pump(
        tester,
        mainNavigationOverrides(offline: offline),
      );
      final lock = find.descendant(
        of: find.byType(BranchEmployeeHeader),
        matching: find.byTooltip(
          offline
              ? 'Kunci layar: butuh internet untuk membuka kunci.'
              : 'Kunci layar',
        ),
      );
      expect(lock, findsOneWidget);
      final button = find.ancestor(of: lock, matching: find.byType(IconButton));
      expect(tester.widget<IconButton>(button).onPressed == null, offline);
      await tester.tap(lock);
      await tester.pump();
      expect(container.read(lockProvider), !offline);
      if (offline) {
        await tester.longPress(lock);
        await tester.pumpAndSettle();
        expect(
          find.text('Kunci layar: butuh internet untuk membuka kunci.'),
          findsOneWidget,
        );
      }
    });
  }

  for (final fails in [false, true]) {
    testWidgets(
      'tautan Cabang Manajer menunggu hasil token tanpa pindah rute (galat $fails)',
      (tester) async {
        final token = Completer<String?>();
        final (_, router) = await _pump(
          tester,
          mainNavigationOverrides(
            role: StoreRole.manager,
            branches: navigationBranches(canManage: true),
            loadToken: (_) => token.future,
          ),
          location: '/branches',
          settle: false,
        );
        expect(router.routeInformationProvider.value.uri.path, '/branches');
        expect(find.text('Gunakan cabang'), findsNothing);
        expect(find.text('Buat cabang'), findsNothing);
        expect(find.widgetWithText(TextButton, outletName), findsNothing);
        if (fails) {
          token.completeError(StateError('Penyimpanan tidak tersedia'));
        } else {
          token.complete('token-uji');
        }
        await tester.pumpAndSettle();
        expect(
          router.routeInformationProvider.value.uri.path,
          fails ? '/branches' : '/dashboard',
        );
        expect(find.text('Gunakan cabang'), findsNothing);
        expect(find.text('Buat cabang'), findsNothing);
      },
    );
  }

  testWidgets('tautan Cabang di perangkat bertoken kembali ke POS Kasir', (
    tester,
  ) async {
    final (_, router) = await _pump(
      tester,
      mainNavigationOverrides(
        role: StoreRole.cashier,
        loadToken: (_) => 'token-uji',
      ),
      location: '/branches',
    );
    expect(router.routeInformationProvider.value.uri.path, '/pos');
    expect(find.text('Gunakan cabang'), findsNothing);
  });

  testWidgets(
    'Pemilik pada perangkat bertoken tetap mengakses Cabang dan /branches (K35)',
    (tester) async {
      const user = User(
        id: 'user-uji',
        appMetadata: {},
        userMetadata: {},
        aud: 'authenticated',
        createdAt: '',
        email: 'owner@example.test',
      );
      final auth = StreamController<AuthState>();
      addTearDown(auth.close);
      final (_, router) = await _pump(tester, [
        ...mainNavigationOverrides(
          loadToken: (_) => 'token-uji',
          sessionUser: (ref) =>
              ref.watch(authStateProvider).value?.session?.user,
        ),
        deviceRosterProvider.overrideWith(
          (_) async => (storeId: 'outlet', employees: <DeviceEmployee>[]),
        ),
        authStateProvider.overrideWith((_) => auth.stream),
      ]);
      auth.add(
        AuthState(
          AuthChangeEvent.signedIn,
          Session(
            accessToken: 'sesi-kata-sandi',
            tokenType: 'bearer',
            user: user,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextButton, outletName), findsOneWidget);
      router.go('/branches');
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/branches');
      expect(find.text('Gunakan cabang'), findsOneWidget);
    },
  );
}
