import 'package:etoong/config/app_access.dart';
import 'package:etoong/config/app_router.dart';
import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/business_overview/models/business_overview.dart';
import 'package:etoong/features/business_overview/providers/business_overview_provider.dart';
import 'package:etoong/features/business_overview/repositories/business_overview_repository.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/employees/models/team_member.dart';
import 'package:etoong/features/employees/providers/team_providers.dart';
import 'package:etoong/features/lock/providers/lock_provider.dart';
import 'package:etoong/features/lock/widgets/lock_host.dart';
import 'package:etoong/features/purchasing/models/purchase_invoice.dart';
import 'package:etoong/features/purchasing/providers/purchasing_providers.dart';
import 'package:etoong/models/stock_movement.dart';
import 'package:etoong/models/stock_opname_session.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/inventory_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/stock_opname_provider.dart';
import 'package:etoong/providers/workspace_provider.dart';
import 'package:etoong/widgets/app_bar_navigation_lead.dart';
import 'package:etoong/widgets/app_drawer.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../support/main_navigation_fixtures.dart';

class _OverviewRepo extends BusinessOverviewRepository {
  @override
  Future<BusinessOverview> fetchOverview({int days = 7}) async =>
      BusinessOverview(
        generatedAt: DateTime.utc(2026, 12, 2, 8, 0),
        days: days,
        totals: const BusinessOverviewTotals(
          netSalesToday: 1200000,
          transactionCountToday: 15,
          voidedCountToday: 0,
          voidedAmountToday: 0,
          netSalesRange: 5400000,
          openShiftCount: 1,
          staleOpenShiftCount: 0,
          lowStockCount: 2,
        ),
        stores: const [
          BusinessOverviewStore(
            storeId: 'outlet',
            name: outletName,
            netSalesToday: 1200000,
            transactionCountToday: 15,
            voidedCountToday: 0,
            voidedAmountToday: 0,
            netSalesRange: 5400000,
            daily: [],
            openShiftCount: 1,
            staleOpenShiftCount: 0,
            lowStockCount: 2,
          ),
        ],
      );
}

class _TeamNotifier extends TeamListNotifier {
  @override
  Future<List<TeamMember>> build() async => const [];
}

class _EmptyPurchases extends PurchaseInvoicesNotifier {
  @override
  Future<List<PurchaseInvoice>> build() async => const [];
}

class _EmptyOpnames extends StockOpnameSessionsNotifier {
  @override
  Future<List<StockOpnameSession>> build() async => const [];
}

Future<ProviderContainer> _pumpApp(
  WidgetTester tester, {
  String role = StoreRole.owner,
  OwnerWorkspace workspace = OwnerWorkspace.outlet,
  String initialPath = '/dashboard',
  String? deviceToken,
  Size size = const Size(360, 800),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final container = ProviderContainer.test(
    overrides: [
      ...mainNavigationOverrides(
        role: role,
        loadToken: (_) => deviceToken,
      ),
      currentUserIdProvider.overrideWithValue('user-uji'),
      appAccessProvider.overrideWith((_) => AppAccessState.ready),
      businessOverviewRepositoryProvider.overrideWithValue(_OverviewRepo()),
      teamListProvider.overrideWith(_TeamNotifier.new),
      purchaseInvoicesProvider.overrideWith(_EmptyPurchases.new),
      stockOpnameSessionsProvider.overrideWith(_EmptyOpnames.new),
      stockMovementsProvider.overrideWith((_) async => const <StockMovement>[]),
    ],
  );
  addTearDown(container.dispose);

  if (role == StoreRole.owner) {
    if (workspace == OwnerWorkspace.outlet) {
      container.read(workspaceProvider.notifier).enterOutlet();
    } else {
      container.read(workspaceProvider.notifier).enterPusat();
    }
  }

  await container.read(appAccessProvider.future);
  await container.read(storeAccessProvider.future);
  await container.read(deviceTokenProvider.future);

  final router = container.read(routerProvider);
  router.go(initialPath);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        theme: AppTheme.lightTheme,
        routerConfig: router,
        builder: (_, child) => LockHost(
          enabled: false,
          allowManualLock: true,
          backButtonDispatcher: router.backButtonDispatcher,
          child: child!,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  group('F1-2 Back terpusat (U10)', () {
    for (final spec in [
      (
        label: 'Pemilik pusat',
        role: StoreRole.owner,
        workspace: OwnerWorkspace.pusat,
        token: null as String?,
        menuPath: '/products/categories',
        expectedHome: '/business',
      ),
      (
        label: 'Pemilik outlet',
        role: StoreRole.owner,
        workspace: OwnerWorkspace.outlet,
        token: null as String?,
        menuPath: '/products/categories',
        expectedHome: '/dashboard',
      ),
      (
        label: 'Manajer',
        role: StoreRole.manager,
        workspace: OwnerWorkspace.outlet,
        token: null as String?,
        menuPath: '/reports',
        expectedHome: '/dashboard',
      ),
      (
        label: 'Kasir',
        role: StoreRole.cashier,
        workspace: OwnerWorkspace.outlet,
        token: 'tok-kasir' as String?,
        menuPath: '/dashboard',
        expectedHome: '/pos',
      ),
      (
        label: 'Gudang',
        role: StoreRole.staff,
        workspace: OwnerWorkspace.outlet,
        token: null as String?,
        menuPath: '/inventory',
        expectedHome: '/dashboard',
      ),
      (
        label: 'Karyawan',
        role: StoreRole.owner,
        workspace: OwnerWorkspace.outlet,
        token: null as String?,
        menuPath: '/settings/karyawan',
        expectedHome: '/dashboard',
      ),
    ]) {
      testWidgets(
        'Back dari ${spec.menuPath} (${spec.label}) kembali ke ${spec.expectedHome}',
        (tester) async {
          final container = await _pumpApp(
            tester,
            role: spec.role,
            workspace: spec.workspace,
            deviceToken: spec.token,
            initialPath: spec.menuPath,
          );
          final router = container.read(routerProvider);
          expect(router.state.uri.path, spec.menuPath);

          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();

          expect(router.state.uri.path, spec.expectedHome);
          expect(find.text('Keluar dari aplikasi?'), findsNothing);
        },
      );
    }

    testWidgets(
      'Back di halaman utama memunculkan dialog konfirmasi keluar (Batal / Keluar)',
      (tester) async {
        var systemPopCalled = false;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'SystemNavigator.pop') {
            systemPopCalled = true;
          }
          return null;
        });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, null);
        });

        final container = await _pumpApp(
          tester,
          role: StoreRole.owner,
          workspace: OwnerWorkspace.pusat,
          initialPath: '/business',
        );
        final router = container.read(routerProvider);

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();

        expect(find.text('Keluar dari aplikasi?'), findsOneWidget);
        expect(
          find.text(
            'Data tetap tersimpan. Pilih Kunci layar bila hanya meninggalkan perangkat sebentar.',
          ),
          findsOneWidget,
        );
        final cancelBtn = find.widgetWithText(TextButton, 'Batal');
        final exitBtn = find.widgetWithText(FilledButton, 'Keluar');
        expect(cancelBtn, findsOneWidget);
        expect(exitBtn, findsOneWidget);
        expect(tester.getSize(cancelBtn).height, greaterThanOrEqualTo(48));
        expect(tester.getSize(exitBtn).height, greaterThanOrEqualTo(48));

        // Batal menutup dialog dan tetap di halaman utama.
        await tester.tap(cancelBtn);
        await tester.pumpAndSettle();
        expect(find.text('Keluar dari aplikasi?'), findsNothing);
        expect(systemPopCalled, isFalse);
        expect(router.state.uri.path, '/business');

        // Back ulang -> Keluar memanggil SystemNavigator.pop.
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Keluar'));
        await tester.pumpAndSettle();
        expect(systemPopCalled, isTrue);
      },
    );

    testWidgets('halaman yang dibuka dengan push tetap pop biasa', (
      tester,
    ) async {
      final container = await _pumpApp(
        tester,
        role: StoreRole.owner,
        workspace: OwnerWorkspace.outlet,
        initialPath: '/purchasing',
      );
      final router = container.read(routerProvider);
      router.push('/purchasing/inv-1');
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/purchasing/inv-1');

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/purchasing');
      expect(find.text('Keluar dari aplikasi?'), findsNothing);
    });

    testWidgets('Back saat drawer ponsel terbuka menutup drawer lebih dulu', (
      tester,
    ) async {
      final container = await _pumpApp(
        tester,
        role: StoreRole.owner,
        workspace: OwnerWorkspace.outlet,
        initialPath: '/reports',
        size: const Size(360, 800),
      );
      final router = container.read(routerProvider);

      await tester.tap(find.byTooltip('Buka menu').first);
      await tester.pumpAndSettle();
      expect(find.byType(AppDrawer), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.byType(AppDrawer), findsNothing);
      expect(router.state.uri.path, '/reports');
    });

    testWidgets('Layar kunci tetap menahan Back', (tester) async {
      final container = await _pumpApp(
        tester,
        role: StoreRole.owner,
        workspace: OwnerWorkspace.outlet,
        initialPath: '/reports',
      );
      container.read(lockProvider.notifier).lock();
      await tester.pumpAndSettle();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(container.read(lockProvider), isTrue);
      expect(container.read(routerProvider).state.uri.path, '/reports');
      expect(find.text('Keluar dari aplikasi?'), findsNothing);
    });

    testWidgets(
      'appBarNavigationLead tombol kembali menghormati PopScope halaman pushed',
      (tester) async {
        var popScopeCalled = false;
        final router = GoRouter(
          initialLocation: '/',
          routes: [
            GoRoute(
              path: '/',
              builder: (_, _) => const Scaffold(body: Text('Root')),
            ),
            GoRoute(
              path: '/pushed',
              builder: (context, _) => PopScope(
                canPop: false,
                onPopInvokedWithResult: (didPop, _) {
                  if (!didPop) popScopeCalled = true;
                },
                child: Scaffold(
                  appBar: AppBar(leading: appBarNavigationLead(context)),
                  body: const Text('Form'),
                ),
              ),
            ),
          ],
        );
        addTearDown(router.dispose);

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp.router(
              theme: AppTheme.lightTheme,
              routerConfig: router,
            ),
          ),
        );
        await tester.pumpAndSettle();
        router.push('/pushed');
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Kembali'));
        await tester.pumpAndSettle();

        expect(popScopeCalled, isTrue);
        expect(find.text('Form'), findsOneWidget);
      },
    );
  });
}
