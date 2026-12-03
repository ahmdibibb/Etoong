import 'package:etoong/config/app_access.dart';
import 'package:etoong/config/app_navigation.dart';
import 'package:etoong/config/app_router.dart';
import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/feature_flags.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/activity_log/models/activity_log_entry.dart';
import 'package:etoong/features/activity_log/providers/activity_log_provider.dart';
import 'package:etoong/features/activity_log/repositories/activity_log_repository.dart';
import 'package:etoong/features/business_overview/models/business_overview.dart';
import 'package:etoong/features/business_overview/providers/business_overview_provider.dart';
import 'package:etoong/features/business_overview/repositories/business_overview_repository.dart';
import 'package:etoong/features/employees/models/team_member.dart';
import 'package:etoong/features/employees/providers/team_providers.dart';
import 'package:etoong/features/purchasing/models/purchase_invoice.dart';
import 'package:etoong/features/purchasing/providers/purchasing_providers.dart';
import 'package:etoong/models/cart_item.dart';
import 'package:etoong/models/product.dart';
import 'package:etoong/models/stock_movement.dart';
import 'package:etoong/models/stock_opname_session.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/cart_provider.dart';
import 'package:etoong/providers/inventory_provider.dart';
import 'package:etoong/providers/stock_opname_provider.dart';
import 'package:etoong/providers/workspace_provider.dart';
import 'package:etoong/widgets/app_drawer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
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

class _ActivityRepo extends ActivityLogRepository {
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

class _SeededCart extends CartNotifier {
  @override
  List<CartItem> build() => [
    CartItem(
      product: Product(
        id: 'kopi',
        name: 'Kopi Susu Gula Aren Spesial Ukuran Besar',
        category: 'Minuman',
        price: 25000,
        currentStock: 8,
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      ),
      quantity: 2,
    ),
  ];
}

Future<void> _pumpShell(
  WidgetTester tester, {
  required Size size,
  double textScale = 1.0,
  String role = StoreRole.owner,
  OwnerWorkspace workspace = OwnerWorkspace.outlet,
  String initialPath = '/dashboard',
  String? deviceToken,
  bool withCart = false,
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
      activityLogRepositoryProvider.overrideWithValue(_ActivityRepo()),
      teamListProvider.overrideWith(_TeamNotifier.new),
      purchaseInvoicesProvider.overrideWith(_EmptyPurchases.new),
      stockOpnameSessionsProvider.overrideWith(_EmptyOpnames.new),
      stockMovementsProvider.overrideWith((_) async => const <StockMovement>[]),
      if (withCart) cartProvider.overrideWith(_SeededCart.new),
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

  final router = container.read(routerProvider);
  addTearDown(router.dispose);
  router.go(initialPath);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        theme: AppTheme.lightTheme,
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void _expectTarget(WidgetTester tester, Finder finder) {
  final size = tester.getSize(finder);
  expect(size.width, greaterThanOrEqualTo(48), reason: 'width $finder');
  expect(size.height, greaterThanOrEqualTo(48), reason: 'height $finder');
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  final roleCases = [
    (
      label: 'Pemilik pusat',
      role: StoreRole.owner,
      workspace: OwnerWorkspace.pusat,
      path: '/business',
      token: null,
    ),
    (
      label: 'Pemilik outlet',
      role: StoreRole.owner,
      workspace: OwnerWorkspace.outlet,
      path: '/dashboard',
      token: null,
    ),
    (
      label: 'Manajer',
      role: StoreRole.manager,
      workspace: OwnerWorkspace.outlet,
      path: '/dashboard',
      token: 'tok-1',
    ),
    (
      label: 'Kasir',
      role: StoreRole.cashier,
      workspace: OwnerWorkspace.outlet,
      path: '/pos',
      token: 'tok-1',
    ),
    (
      label: 'Gudang',
      role: StoreRole.warehouse,
      workspace: OwnerWorkspace.outlet,
      path: '/dashboard',
      token: 'tok-1',
    ),
  ];

  for (final item in roleCases) {
    testWidgets(
      'tablet menampilkan menu samping permanen dan tujuan sama dengan drawer (${item.label})',
      (tester) async {
        await _pumpShell(
          tester,
          size: const Size(1280, 800),
          role: item.role,
          workspace: item.workspace,
          initialPath: item.path,
          deviceToken: item.token,
        );

        expect(tester.takeException(), isNull);
        expect(find.byType(AppDrawer), findsNothing);
        expect(find.byKey(const ValueKey('tablet-side-menu')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('tablet-side-menu-toggle')),
          findsOneWidget,
        );
        expect(find.byTooltip('Buka menu'), findsOneWidget);

        final expected = visibleDestinations(
          NavigationContext(
            access: navigationAccess(item.role),
            branches: navigationBranches(canManage: item.role == StoreRole.owner),
            isRekapKasEnabled: FeatureFlags.isRekapKasEnabled,
            isAttendanceEnabled: FeatureFlags.isAbsensiEnabled,
            hasEmailMembers: false,
            isCashierMode: item.token != null,
            workspace: item.workspace,
          ),
        ).where((d) => d.destination.action == AppDestinationAction.navigate);

        final sideMenu = find.byKey(const ValueKey('tablet-side-menu'));
        final menuScrollable = find
            .descendant(of: sideMenu, matching: find.byType(Scrollable))
            .first;
        for (final dest in expected) {
          final tooltipFinder = find.descendant(
            of: sideMenu,
            matching: find.byTooltip(dest.destination.label),
          );
          await tester.scrollUntilVisible(
            tooltipFinder,
            120,
            scrollable: menuScrollable,
          );
          expect(
            tooltipFinder,
            findsOneWidget,
            reason: 'Tooltip ${dest.destination.label} harus ada di menu sempit',
          );
        }

        // Hamburger di TabletSideMenu melebarkan menu sehingga nama tujuan terlihat.
        await tester.tap(find.byKey(const ValueKey('tablet-side-menu-toggle')));
        await tester.pumpAndSettle();
        final menuListView = find.descendant(
          of: sideMenu,
          matching: find.byType(ListView),
        );
        final expandedScrollable = find
            .descendant(of: sideMenu, matching: find.byType(Scrollable))
            .first;
        // Kembalikan guliran daftar tujuan ke atas setelah loop tooltip.
        await tester.drag(menuListView, const Offset(0, 600));
        await tester.pumpAndSettle();
        for (final dest in expected) {
          final labelFinder = find.descendant(
            of: menuListView,
            matching: find.text(dest.destination.label),
          );
          await tester.scrollUntilVisible(
            labelFinder,
            120,
            scrollable: expandedScrollable,
          );
          expect(labelFinder, findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('menu samping tablet tidak ikut tergulir saat konten digulir', (
    tester,
  ) async {
    await _pumpShell(
      tester,
      size: const Size(1024, 720),
      role: StoreRole.owner,
      workspace: OwnerWorkspace.pusat,
      initialPath: '/business',
    );

    final sideMenu = find.byKey(const ValueKey('tablet-side-menu'));
    final lockInMenu = find.descendant(
      of: sideMenu,
      matching: find.byTooltip('Kunci layar'),
    );
    final beforeTop = tester.getTopLeft(sideMenu);
    final beforeLockTop = tester.getTopLeft(lockInMenu);

    // Gulir konten halaman Ringkasan Usaha.
    await tester.drag(
      find.byType(SingleChildScrollView).last,
      const Offset(0, -400),
    );
    await tester.pumpAndSettle();

    expect(tester.getTopLeft(sideMenu), beforeTop);
    expect(tester.getTopLeft(lockInMenu), beforeLockTop);
  });

  testWidgets('HP portrait tetap memakai AppDrawer dan bukan menu permanen', (
    tester,
  ) async {
    await _pumpShell(
      tester,
      size: const Size(360, 800),
      role: StoreRole.owner,
      workspace: OwnerWorkspace.outlet,
      initialPath: '/dashboard',
    );

    expect(find.byKey(const ValueKey('tablet-side-menu')), findsNothing);
    expect(find.byType(AppDrawer), findsNothing);

    await tester.tap(find.byTooltip('Buka menu'));
    await tester.pumpAndSettle();

    expect(find.byType(AppDrawer), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final size in [const Size(1024, 720), const Size(1280, 800)]) {
    for (final scale in [1.0, 1.5, 2.0]) {
      testWidgets(
        'layout menu samping sempit dan lebar bebas overflow ${size.width.toInt()}x${size.height.toInt()} x $scale',
        (tester) async {
          await _pumpShell(
            tester,
            size: size,
            textScale: scale,
            role: StoreRole.owner,
            workspace: OwnerWorkspace.outlet,
            initialPath: '/dashboard',
          );

          final sideMenu = find.byKey(const ValueKey('tablet-side-menu'));
          expect(sideMenu, findsOneWidget);
          _expectTarget(
            tester,
            find.byKey(const ValueKey('tablet-side-menu-toggle')),
          );
          _expectTarget(
            tester,
            find.descendant(
              of: sideMenu,
              matching: find.byTooltip('Beranda'),
            ),
          );
          _expectTarget(
            tester,
            find.descendant(
              of: sideMenu,
              matching: find.byTooltip('Kunci layar'),
            ),
          );
          expect(tester.takeException(), isNull);

          // Lebarkan menu lewat hamburger di TabletSideMenu.
          await tester.tap(find.byKey(const ValueKey('tablet-side-menu-toggle')));
          await tester.pumpAndSettle();
          expect(
            find.descendant(of: sideMenu, matching: find.text('Beranda')),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets(
    'layar POS di tablet 1024x720 skala 2.0 tetap muat dengan menu sempit dan lebar tanpa overflow',
    (tester) async {
      await _pumpShell(
        tester,
        size: const Size(1024, 720),
        textScale: 2.0,
        role: StoreRole.cashier,
        workspace: OwnerWorkspace.outlet,
        initialPath: '/pos',
        deviceToken: 'tok-1',
        withCart: true,
      );

      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('tablet-side-menu')), findsOneWidget);
      expect(find.text('Bayar'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('tablet-side-menu-toggle')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Bayar'), findsOneWidget);
    },
  );
}
