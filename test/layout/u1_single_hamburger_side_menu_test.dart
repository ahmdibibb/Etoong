import 'package:etoong/config/app_access.dart';
import 'package:etoong/config/app_router.dart';
import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/activity_log/models/activity_log_entry.dart';
import 'package:etoong/features/activity_log/providers/activity_log_provider.dart';
import 'package:etoong/features/activity_log/repositories/activity_log_repository.dart';
import 'package:go_router/go_router.dart';
import 'package:etoong/features/business_overview/models/business_overview.dart';
import 'package:etoong/features/business_overview/providers/business_overview_provider.dart';
import 'package:etoong/features/business_overview/repositories/business_overview_repository.dart';
import 'package:etoong/features/devices/models/device_models.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/devices/services/device_service.dart';
import 'package:etoong/features/employees/models/team_member.dart';
import 'package:etoong/features/employees/providers/team_providers.dart';
import 'package:etoong/features/purchasing/models/purchase_invoice.dart';
import 'package:etoong/features/purchasing/providers/purchasing_providers.dart';
import 'package:etoong/models/cart_item.dart';
import 'package:etoong/models/product.dart';
import 'package:etoong/models/product_category.dart';
import 'package:etoong/models/stock_movement.dart';
import 'package:etoong/models/stock_opname_session.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/cart_provider.dart';
import 'package:etoong/providers/inventory_provider.dart';
import 'package:etoong/providers/product_provider.dart';
import 'package:etoong/providers/stock_opname_provider.dart';
import 'package:etoong/providers/workspace_provider.dart';
import 'package:etoong/widgets/app_bar_navigation_lead.dart';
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
        generatedAt: DateTime.utc(2026, 12, 3, 8, 0),
        days: days,
        totals: const BusinessOverviewTotals(
          netSalesToday: 1200000,
          transactionCountToday: 15,
          voidedCountToday: 0,
          voidedAmountToday: 0,
          netSalesRange: 5400000,
          openShiftCount: 1,
          staleOpenShiftCount: 0,
          lowStockCount: 0,
        ),
        stores: const [],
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
        name: 'Kopi Susu',
        category: 'Minuman',
        price: 20000,
        currentStock: 10,
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      ),
      quantity: 2,
    ),
  ];
}

class _Devices implements DeviceService {
  @override
  Future<List<RegisteredDevice>> listDevices() async => const [];

  @override
  Future<List<PairingCode>> listPairingCodes(String storeId) async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _pumpShell(
  WidgetTester tester, {
  required Size size,
  double textScale = 1.0,
  required String path,
  OwnerWorkspace workspace = OwnerWorkspace.pusat,
  bool withCart = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final container = ProviderContainer.test(
    overrides: [
      ...mainNavigationOverrides(role: StoreRole.owner),
      currentUserIdProvider.overrideWithValue('user-uji'),
      appAccessProvider.overrideWith((_) => AppAccessState.ready),
      businessOverviewRepositoryProvider.overrideWithValue(_OverviewRepo()),
      activityLogRepositoryProvider.overrideWithValue(_ActivityRepo()),
      teamListProvider.overrideWith(_TeamNotifier.new),
      purchaseInvoicesProvider.overrideWith(_EmptyPurchases.new),
      stockOpnameSessionsProvider.overrideWith(_EmptyOpnames.new),
      stockMovementsProvider.overrideWith((_) async => const <StockMovement>[]),
      deviceServiceProvider.overrideWithValue(_Devices()),
      productCategoryUsageProvider.overrideWith(
        (_) async => const <ProductCategoryUsage>[],
      ),
      if (withCart) cartProvider.overrideWith(_SeededCart.new),
    ],
  );
  addTearDown(container.dispose);

  if (workspace == OwnerWorkspace.outlet) {
    container.read(workspaceProvider.notifier).enterOutlet();
  } else {
    container.read(workspaceProvider.notifier).enterPusat();
  }

  final router = container.read(routerProvider);
  addTearDown(router.dispose);
  router.go(path);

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

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  testWidgets(
    'tablet hanya punya satu hamburger di bagian atas TabletSideMenu, melebarkan menampilkan Etoong',
    (tester) async {
      await _pumpShell(
        tester,
        size: const Size(1280, 800),
        path: '/dashboard',
        workspace: OwnerWorkspace.outlet,
        withCart: true,
      );

      final sideMenu = find.byKey(const ValueKey('tablet-side-menu'));
      final toggle = find.byKey(const ValueKey('tablet-side-menu-toggle'));
      expect(toggle, findsOneWidget);
      expect(
        find.descendant(of: sideMenu, matching: toggle),
        findsOneWidget,
      );
      expect(tester.getSize(toggle).height, greaterThanOrEqualTo(48));
      expect(find.byTooltip('Buka menu'), findsOneWidget);
      expect(find.byIcon(Icons.menu_rounded), findsOneWidget);

      // Badge keranjang tetap ada di item Kasir menu samping.
      expect(
        find.descendant(
          of: sideMenu,
          matching: find.byType(Badge),
        ),
        findsOneWidget,
      );

      // Lebarkan menu: Etoong tampil di sebelah hamburger, tooltip jadi Sempitkan menu.
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: sideMenu, matching: find.text('Etoong')),
        findsOneWidget,
      );
      expect(find.byTooltip('Sempitkan menu'), findsOneWidget);

      // Sempitkan kembali.
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: sideMenu, matching: find.text('Etoong')),
        findsNothing,
      );
      expect(find.byTooltip('Buka menu'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('appBarNavigationLead mengembalikan null di tablet tanpa pop dan Kembali bila canPop', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1024, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (context, _) => Scaffold(
            appBar: AppBar(
              leading: appBarNavigationLead(context),
              automaticallyImplyLeading: false,
              title: const Text('Akar'),
            ),
            body: TextButton(
              onPressed: () => context.push('/child'),
              child: const Text('Buka anak'),
            ),
          ),
        ),
        GoRoute(
          path: '/child',
          builder: (context, _) => Scaffold(
            appBar: AppBar(
              leading: appBarNavigationLead(context),
              automaticallyImplyLeading: false,
              title: const Text('Anak'),
            ),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Buka menu'), findsNothing);
    expect(find.byTooltip('Kembali'), findsNothing);

    await tester.tap(find.text('Buka anak'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Kembali'), findsOneWidget);
  });

  testWidgets('HP tetap memakai hamburger di layar dan badge keranjang', (
    tester,
  ) async {
    await _pumpShell(
      tester,
      size: const Size(360, 800),
      path: '/dashboard',
      workspace: OwnerWorkspace.outlet,
      withCart: true,
    );

    expect(find.byKey(const ValueKey('tablet-side-menu')), findsNothing);
    expect(find.byTooltip('Buka menu'), findsOneWidget);
    await tester.tap(find.byTooltip('Buka menu'));
    await tester.pumpAndSettle();
    expect(find.byType(AppDrawer), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  final tabRoutes = <(String label, String path, OwnerWorkspace ws)>[
    ('Ringkasan Usaha', '/business', OwnerWorkspace.pusat),
    ('Beranda outlet', '/dashboard', OwnerWorkspace.outlet),
    ('Laporan', '/reports', OwnerWorkspace.pusat),
    ('Produk', '/products', OwnerWorkspace.outlet),
    ('Pengaturan', '/settings', OwnerWorkspace.pusat),
    ('Karyawan', '/settings/karyawan', OwnerWorkspace.pusat),
    ('Log Aktivitas', '/activity-log', OwnerWorkspace.pusat),
    ('Kategori', '/products/categories', OwnerWorkspace.pusat),
    ('Cabang', '/branches', OwnerWorkspace.pusat),
    ('Perangkat', '/settings/perangkat', OwnerWorkspace.pusat),
  ];

  for (final tab in tabRoutes) {
    for (final size in const [Size(1024, 720), Size(1280, 800)]) {
      for (final scale in [1.0, 1.5, 2.0]) {
        testWidgets(
          'tab ${tab.$1} ${size.width.toInt()}x${size.height.toInt()} × $scale tanpa hamburger layar & nol overflow',
          (tester) async {
            await _pumpShell(
              tester,
              size: size,
              textScale: scale,
              path: tab.$2,
              workspace: tab.$3,
            );

            expect(tester.takeException(), isNull);
            final sideMenu = find.byKey(const ValueKey('tablet-side-menu'));
            expect(sideMenu, findsOneWidget);
            expect(find.byTooltip('Buka menu'), findsOneWidget);
            expect(
              find.descendant(
                of: sideMenu,
                matching: find.byTooltip('Buka menu'),
              ),
              findsOneWidget,
            );
            // Pastikan tidak ada AppHamburgerButton yang terlihat di area konten.
            expect(find.byIcon(Icons.menu_rounded), findsOneWidget);
          },
        );
      }
    }
  }
}
