import 'package:etoong/config/app_access.dart';
import 'package:etoong/config/app_router.dart';
import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/devices/models/device_models.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/purchasing/models/purchase_invoice.dart';
import 'package:etoong/features/purchasing/providers/purchasing_providers.dart';
import 'package:etoong/models/stock_movement.dart';
import 'package:etoong/models/stock_opname_session.dart';
import 'package:etoong/providers/inventory_provider.dart';
import 'package:etoong/providers/stock_opname_provider.dart';
import 'package:etoong/providers/workspace_provider.dart';
import 'package:etoong/screens/dashboard/dashboard_screen.dart';
import 'package:etoong/screens/pos/pos_screen.dart';
import 'package:etoong/screens/pos/widgets/product_card.dart';
import 'package:etoong/screens/products/product_list_screen.dart';
import 'package:etoong/screens/reports/report_screen.dart';
import 'package:etoong/screens/settings/settings_screen.dart';
import 'package:etoong/widgets/app_drawer.dart';
import 'package:etoong/widgets/branch_employee_header.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../support/main_navigation_fixtures.dart';

const _viewports = [
  Size(360, 800),
  Size(800, 360),
  Size(800, 1280),
  Size(1280, 800),
];

class _EmptyPurchases extends PurchaseInvoicesNotifier {
  @override
  Future<List<PurchaseInvoice>> build() async => const [];
}

class _EmptyOpnames extends StockOpnameSessionsNotifier {
  @override
  Future<List<StockOpnameSession>> build() async => const [];
}

void _target(WidgetTester tester, Finder finder) {
  final size = tester.getSize(finder);
  expect(size.width, greaterThanOrEqualTo(48), reason: '$finder');
  expect(size.height, greaterThanOrEqualTo(48), reason: '$finder');
  expect(finder.hitTestable(), findsOneWidget);
}

Future<void> _pump(
  WidgetTester tester,
  String path,
  Size size,
  double scale, {
  String role = StoreRole.manager,
  bool hasProducts = true,
  String? deviceToken,
  String? deviceStoreId,
  bool enterOutlet = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  final padding = FakeViewPadding(
    top: 24,
    bottom: 16,
    left: size.width > size.height ? 24 : 0,
  );
  tester.view.padding = padding;
  tester.view.viewPadding = padding;
  addTearDown(tester.view.reset);
  final container = ProviderContainer.test(
    overrides: [
      ...mainNavigationOverrides(
        role: role,
        branches: navigationBranches(
          canManage: role == StoreRole.owner || role == StoreRole.manager,
        ),
        hasProducts: hasProducts,
        loadToken: (_) => deviceToken,
      ),
      if (deviceStoreId != null)
        deviceRosterProvider.overrideWith(
          (_) async => (storeId: deviceStoreId, employees: <DeviceEmployee>[]),
        ),
      purchaseInvoicesProvider.overrideWith(_EmptyPurchases.new),
      stockOpnameSessionsProvider.overrideWith(_EmptyOpnames.new),
      stockMovementsProvider.overrideWith((_) async => const <StockMovement>[]),
      appAccessProvider.overrideWith((_) => AppAccessState.ready),
    ],
  );
  if (enterOutlet) {
    container.read(workspaceProvider.notifier).enterOutlet();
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
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  expect(router.routeInformationProvider.value.uri.path, path);
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  for (final (path, screen) in const [
    ('/dashboard', DashboardScreen),
    ('/pos', PosScreen),
    ('/products', ProductListScreen),
    ('/reports', ReportScreen),
    ('/settings', SettingsScreen),
  ]) {
    for (final size in _viewports) {
      for (final scale in [1.0, 1.5, 2.0]) {
        testWidgets('$path ${size.width}x${size.height} × $scale', (
          tester,
        ) async {
          await _pump(tester, path, size, scale);
          final header = find.byType(BranchEmployeeHeader);
          expect(find.byType(screen), findsOneWidget);
          if (size.shortestSide >= 600) {
            expect(header, findsNothing);
            final sideMenu = find.byKey(const ValueKey('tablet-side-menu'));
            final lock = find.descendant(
              of: sideMenu,
              matching: find.byTooltip('Kunci layar'),
            );
            expect(lock, findsOneWidget);
            _target(tester, lock);
          } else {
            final lock = find.descendant(
              of: header,
              matching: find.byTooltip('Kunci layar'),
            );
            expect(header, findsOneWidget);
            expect(lock, findsOneWidget);
            _target(tester, lock);
            _target(tester, find.widgetWithText(TextButton, outletName));
          }
          expect(
            MediaQuery.paddingOf(tester.element(find.byType(screen))).top,
            0,
          );

          if (path == '/dashboard') {
            final pos = size.shortestSide >= 600
                ? find.widgetWithText(ElevatedButton, 'Buka Kasir POS')
                : find.widgetWithText(FilledButton, 'Kasir');
            await tester.ensureVisible(pos);
            await tester.pumpAndSettle();
            _target(tester, pos);
          }
          if (path == '/pos' && size.height == 360) {
            expect(tester.getSize(header).height, lessThanOrEqualTo(24 + 52));
            _target(tester, find.byTooltip('Buka menu'));
            _target(tester, find.byType(TextField));
            _target(tester, find.byTooltip('Pesanan tersimpan'));
            _target(tester, find.byType(ProductCard).first);
            await tester.tap(find.byType(ProductCard).first);
            await tester.pumpAndSettle();
            final cart = find
                .ancestor(
                  of: find.text('Lihat Pesanan'),
                  matching: find.byType(InkWell),
                )
                .first;
            _target(tester, cart);
            tester.view.viewInsets = const FakeViewPadding(bottom: 144);
            await tester.pumpAndSettle();
            _target(tester, find.byType(TextField));
            tester.view.resetViewInsets();
            await tester.pumpAndSettle();
            _target(tester, cart);
          }
        });
      }
    }
  }

  for (final size in _viewports) {
    for (final scale in [1.0, 1.5, 2.0]) {
      testWidgets('Dashboard kosong ${size.width}x${size.height} × $scale', (
        tester,
      ) async {
        await _pump(
          tester,
          '/dashboard',
          size,
          scale,
          role: size.width > size.height ? StoreRole.manager : StoreRole.owner,
          hasProducts: false,
          enterOutlet: size.width <= size.height,
        );
        final pos = find.widgetWithText(OutlinedButton, 'Buka Kasir POS');
        await tester.ensureVisible(pos);
        await tester.pumpAndSettle();
        _target(tester, pos);
        await tester.tap(pos);
        await tester.pumpAndSettle();
        expect(find.byType(PosScreen), findsOneWidget);
      });

      testWidgets('Cabang dan drawer ${size.width}x${size.height} × $scale', (
        tester,
      ) async {
        await _pump(tester, '/branches', size, scale);
        final create = find.widgetWithText(FilledButton, 'Buat cabang');
        final use = find.widgetWithText(FilledButton, 'Gunakan cabang');
        final pageScroll = find.byType(Scrollable).last;
        for (final button in [create, use]) {
          await tester.scrollUntilVisible(button, 120, scrollable: pageScroll);
          await tester.pumpAndSettle();
          _target(tester, button);
        }
        final menu = find.byTooltip('Buka menu');
        if (menu.hitTestable().evaluate().isEmpty) {
          await tester.scrollUntilVisible(menu, -120, scrollable: pageScroll);
          await tester.pumpAndSettle();
        }
        _target(tester, menu);
        await tester.tap(menu);
        await tester.pumpAndSettle();
        if (size.shortestSide >= 600) {
          final sideMenu = find.byKey(const ValueKey('tablet-side-menu'));
          expect(
            find.descendant(of: sideMenu, matching: find.text('Kunci layar')),
            findsOneWidget,
          );
          _target(tester, find.byTooltip('Sempitkan menu'));
        } else {
          final drawer = find.byType(AppDrawer);
          expect(
            find.descendant(of: drawer, matching: find.text('Cabang aktif')),
            findsOneWidget,
          );
          _target(tester, find.byTooltip('Tutup menu'));
        }
      });
    }
  }

  testWidgets('Dashboard Gudang/Staf menyembunyikan aksi POS dan kartu penjualan', (
    tester,
  ) async {
    await _pump(
      tester,
      '/dashboard',
      const Size(1280, 800),
      1.0,
      role: StoreRole.staff,
    );
    expect(find.byType(DashboardScreen), findsOneWidget);
    expect(find.text('Beranda Gudang'), findsOneWidget);
    expect(find.text('Buka Kasir POS'), findsNothing);
    expect(find.text('Penjualan Bersih Hari Ini'), findsNothing);
  });

  for (final size in [const Size(360, 800), const Size(1280, 800)]) {
    for (final scale in [1.0, 1.5, 2.0]) {
      testWidgets(
        'Cabang mode kasir Pemilik tanpa penanda Bukan cabang perangkat ${size.width}x${size.height} × $scale',
        (tester) async {
          await _pump(
            tester,
            '/branches',
            size,
            scale,
            role: StoreRole.owner,
            deviceToken: 'token-uji',
            deviceStoreId: 'outlet-b',
          );
          expect(tester.takeException(), isNull);
          expect(find.text('Bukan cabang perangkat'), findsNothing);
          if (size.shortestSide >= 600) {
            expect(find.byType(BranchEmployeeHeader), findsNothing);
            final sideMenu = find.byKey(const ValueKey('tablet-side-menu'));
            _target(
              tester,
              find.descendant(
                of: sideMenu,
                matching: find.byTooltip('Kunci layar'),
              ),
            );
          } else {
            final lock = find.descendant(
              of: find.byType(BranchEmployeeHeader),
              matching: find.byTooltip('Kunci layar'),
            );
            _target(tester, lock);
            _target(tester, find.widgetWithText(TextButton, outletName));
          }
        },
      );
    }
  }
}
