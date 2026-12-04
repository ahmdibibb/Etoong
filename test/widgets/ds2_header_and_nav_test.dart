import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/activity_log/models/activity_log_entry.dart';
import 'package:etoong/features/activity_log/providers/activity_log_provider.dart';
import 'package:etoong/features/activity_log/repositories/activity_log_repository.dart';
import 'package:etoong/features/activity_log/screens/activity_log_screen.dart';
import 'package:etoong/features/business_overview/models/business_overview.dart';
import 'package:etoong/features/business_overview/providers/business_overview_provider.dart';
import 'package:etoong/features/business_overview/repositories/business_overview_repository.dart';
import 'package:etoong/features/business_overview/screens/business_overview_screen.dart';
import 'package:etoong/features/cash_shift/providers/cash_register_status_provider.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/inventory/screens/stock_movement_screen.dart';
import 'package:etoong/features/purchasing/models/purchase_invoice.dart';
import 'package:etoong/features/purchasing/models/supplier.dart';
import 'package:etoong/features/purchasing/providers/purchasing_providers.dart';
import 'package:etoong/features/purchasing/screens/purchase_list_screen.dart';
import 'package:etoong/features/rbac/screens/manage_access_screen.dart';
import 'package:etoong/features/stock_opname/screens/stock_opname_detail_screen.dart';
import 'package:etoong/features/stock_opname/screens/stock_opname_list_screen.dart';
import 'package:etoong/models/product.dart';
import 'package:etoong/models/stock_movement.dart';
import 'package:etoong/models/stock_opname_item.dart';
import 'package:etoong/models/stock_opname_session.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/inventory_provider.dart';
import 'package:etoong/providers/product_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/stock_opname_provider.dart';
import 'package:etoong/providers/transaction_provider.dart';
import 'package:etoong/providers/workspace_provider.dart';
import 'package:etoong/screens/dashboard/widgets/cashier_dashboard_view.dart';
import 'package:etoong/screens/settings/widgets/setting_item_tile.dart';
import 'package:etoong/widgets/app_drawer.dart';
import 'package:etoong/widgets/app_page.dart';
import 'package:etoong/widgets/branch_employee_header.dart';
import 'package:etoong/widgets/tablet_side_menu.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../support/main_navigation_fixtures.dart';

const _sizes = <Size>[
  Size(360, 800),
  Size(393, 851),
  Size(1024, 720),
  Size(1280, 800),
];
const _scales = <double>[1.0, 1.3, 1.5, 2.0];

class _CountingActivityRepo extends ActivityLogRepository {
  int calls = 0;

  @override
  Future<List<ActivityLogEntry>> fetchActivityLog({
    List<String>? storeIds,
    String? actorId,
    List<String>? actions,
    List<String>? excludeActions,
    DateTime? beforeCreatedAt,
    String? beforeId,
    int limit = 50,
  }) async {
    calls++;
    return const [];
  }
}

class _CountingOverviewRepo extends BusinessOverviewRepository {
  int calls = 0;

  @override
  Future<BusinessOverview> fetchOverview({int days = 7}) async {
    calls++;
    return BusinessOverview(
      generatedAt: DateTime.utc(2026, 12, 4, 9),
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
      stores: const [],
    );
  }
}

class _CountingInvoices extends PurchaseInvoicesNotifier {
  int refreshCalls = 0;

  @override
  Future<List<PurchaseInvoice>> build() async => const [];

  @override
  Future<void> refresh() async {
    refreshCalls++;
  }
}

class _CountingSuppliers extends SuppliersNotifier {
  @override
  Future<List<Supplier>> build() async => const [];
}

class _CountingMembers extends StoreMembersNotifier {
  int refreshCalls = 0;

  @override
  Future<List<StoreMember>> build() async => const [];

  @override
  Future<void> refresh() async {
    refreshCalls++;
  }
}

class _CountingOpnameSessions extends StockOpnameSessionsNotifier {
  int refreshCalls = 0;

  @override
  Future<List<StockOpnameSession>> build() async => const [];

  @override
  Future<void> refresh() async {
    refreshCalls++;
  }
}

class _CountingOpnameItems extends StockOpnameItemsNotifier {
  _CountingOpnameItems(super.sessionId, this.onBuild);

  final VoidCallback onBuild;

  @override
  Future<List<StockOpnameItem>> build() async {
    onBuild();
    return const [];
  }
}

class _EmptyProducts extends ProductsNotifier {
  @override
  Future<List<Product>> build() async => const [];
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID', null);
  });

  group('DS-2 AppPage header', () {
    for (final size in _sizes) {
      for (final scale in _scales) {
        for (final withRefresh in [false, true]) {
          for (final count in [0, 1, 2]) {
            testWidgets(
              'AppPage $size skala $scale aksi=$count refresh=$withRefresh',
              (tester) async {
                tester.view.devicePixelRatio = 1;
                tester.view.physicalSize = size;
                addTearDown(tester.view.reset);

                var refreshTaps = 0;
                await tester.pumpWidget(
                  ProviderScope(
                    overrides: mainNavigationOverrides(),
                    child: MaterialApp(
                      theme: AppTheme.lightTheme,
                      builder: (context, child) => MediaQuery(
                        data: MediaQuery.of(
                          context,
                        ).copyWith(textScaler: TextScaler.linear(scale)),
                        child: child!,
                      ),
                      home: AppPage(
                        title: 'Cabang',
                        leading: const BackButton(),
                        onRefresh: withRefresh
                            ? () async => refreshTaps++
                            : null,
                        actions: [
                          if (count >= 1)
                            FilledButton.icon(
                              key: const ValueKey('hdr-act-0'),
                              onPressed: () {},
                              icon: const Icon(Icons.add, size: 18),
                              label: const Text('Tambah'),
                            ),
                          if (count >= 2)
                            OutlinedButton(
                              key: const ValueKey('hdr-act-1'),
                              onPressed: () {},
                              child: const Text('Pemasok'),
                            ),
                        ],
                        child: const Text('Isi'),
                      ),
                    ),
                  ),
                );
                await tester.pumpAndSettle();

                expect(tester.takeException(), isNull);
                final titleRect = tester.getRect(find.text('Cabang'));
                final refreshFinder = find.byTooltip('Muat ulang');
                if (withRefresh) {
                  expect(refreshFinder, findsOneWidget);
                  final rRect = tester.getRect(refreshFinder);
                  expect(rRect.width, greaterThanOrEqualTo(48));
                  expect(rRect.height, greaterThanOrEqualTo(48));
                  expect(rRect.left, greaterThanOrEqualTo(titleRect.right));
                  await tester.tap(refreshFinder);
                  expect(refreshTaps, 1);
                } else {
                  expect(refreshFinder, findsNothing);
                }

                for (var i = 0; i < count; i++) {
                  final rect = tester.getRect(find.byKey(ValueKey('hdr-act-$i')));
                  expect(rect.height, greaterThanOrEqualTo(48));
                  expect(rect.width, greaterThanOrEqualTo(48));
                  if (size.width < 600) {
                    expect(rect.width, lessThan(size.width - 32));
                  }
                }
              },
            );
          }
        }
      }
    }

    testWidgets(
      'HP (<600): aksi panjang pindah ke baris bawah rata kanan, lebar intrinsik',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(360, 800);
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: AppPage(
              title: 'Perangkat & kode pasang',
              leading: const BackButton(),
              onRefresh: () async {},
              actions: [
                OutlinedButton(
                  key: const ValueKey('long-cta'),
                  onPressed: () {},
                  child: const Text('Jadikan perangkat ini kasir outlet'),
                ),
              ],
              child: const Text('Isi'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final headingRect = tester.getRect(find.text('Perangkat & kode pasang'));
        final btnRect = tester.getRect(find.byKey(const ValueKey('long-cta')));
        final refreshRect = tester.getRect(find.byTooltip('Muat ulang'));
        expect(refreshRect.left, greaterThanOrEqualTo(headingRect.right));
        expect(btnRect.top, greaterThanOrEqualTo(headingRect.bottom));
        expect(btnRect.right, closeTo(360 - 16, 1.0));
        expect(btnRect.width, lessThan(360 - 32));
      },
    );
  });

  group('DS-2 gaya navigasi, header tipis, dan item pengaturan', () {
    testWidgets('TabletSideMenu item aktif memakai nav-item-active tanpa garis kiri', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1024, 720);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...mainNavigationOverrides(role: StoreRole.owner),
            workspaceProvider.overrideWith(
              () => WorkspaceNotifier(OwnerWorkspace.pusat),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const Scaffold(
              body: Row(
                children: [
                  TabletSideMenu(currentRoute: '/business', expanded: true),
                  Expanded(child: SizedBox()),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final activeText = tester.widget<Text>(find.text('Ringkasan Usaha'));
      expect(activeText.style?.color, AppColors.primary);
      final activeDeco = tester
          .widgetList<Container>(find.byType(Container))
          .where((c) {
            final d = c.decoration;
            return d is BoxDecoration &&
                d.color == AppColors.accentSurface &&
                d.borderRadius == BorderRadius.circular(AppTheme.radiusMd);
          });
      expect(activeDeco, isNotEmpty);

      final leftAccentBars = tester.widgetList<Container>(
        find.byWidgetPredicate(
          (w) =>
              w is Container &&
              w.constraints?.maxWidth == 3 &&
              w.constraints?.minWidth == 3,
        ),
      );
      expect(leftAccentBars, isEmpty);
    });

    testWidgets('AppDrawer sudut kanan 24, elevasi level 2, dan item aktif #EFF6FF', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(393, 851);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...mainNavigationOverrides(role: StoreRole.owner),
            workspaceProvider.overrideWith(
              () => WorkspaceNotifier(OwnerWorkspace.pusat),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const Scaffold(
              body: AppDrawer(currentRoute: '/business'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final drawer = tester.widget<Drawer>(find.byType(Drawer));
      final shape = drawer.shape as RoundedRectangleBorder;
      expect(
        shape.borderRadius,
        const BorderRadius.only(
          topRight: Radius.circular(AppTheme.radius2xl),
          bottomRight: Radius.circular(AppTheme.radius2xl),
        ),
      );
      expect(drawer.elevation, lessThanOrEqualTo(8));
      final activeDeco = tester
          .widgetList<Container>(find.byType(Container))
          .where((c) {
            final d = c.decoration;
            return d is BoxDecoration &&
                d.color == AppColors.accentSurface &&
                d.borderRadius == BorderRadius.circular(AppTheme.radiusMd);
          });
      expect(activeDeco, isNotEmpty);
    });

    testWidgets('BranchEmployeeHeader punya hairline bawah dan ikon kunci 48 dp', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 800);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...mainNavigationOverrides(
              role: StoreRole.owner,
              userName: 'Budi',
            ),
            workspaceProvider.overrideWith(
              () => WorkspaceNotifier(OwnerWorkspace.pusat),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const Scaffold(body: BranchEmployeeHeader()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Budi · Pemilik'), findsOneWidget);
      final lockRect = tester.getRect(find.byTooltip('Kunci layar'));
      expect(lockRect.width, greaterThanOrEqualTo(48));
      expect(lockRect.height, greaterThanOrEqualTo(48));

      final hasHairline = tester
          .widgetList<Container>(find.byType(Container))
          .any((c) {
            final d = c.decoration;
            return d is BoxDecoration &&
                d.border ==
                    const Border(bottom: BorderSide(color: AppColors.border));
          });
      expect(hasHairline, isTrue);
    });

    testWidgets('SettingItemTile panel kiri aktif memakai gaya nav-item-active', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: SettingItemTile(
              icon: Icons.storefront_rounded,
              title: 'Profil Toko',
              subtitle: 'Info outlet',
              inPane: true,
              selected: true,
              onTap: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      final activeIcon = tester.widget<Icon>(
        find.byIcon(Icons.storefront_rounded),
      );
      expect(activeIcon.color, AppColors.primary);

      final decos = tester.widgetList<DecoratedBox>(find.byType(DecoratedBox));
      final matched = decos.where((box) {
        final d = box.decoration;
        return d is BoxDecoration &&
            d.color == AppColors.accentSurface &&
            d.borderRadius == BorderRadius.circular(AppTheme.radiusMd) &&
            d.border == null;
      });
      expect(matched, isNotEmpty);
    });
  });

  group('DS-2 interaksi onRefresh di semua layar yang dipindah', () {
    testWidgets('ActivityLogScreen tombol Muat ulang memicu refresh', (
      tester,
    ) async {
      final repo = _CountingActivityRepo();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(393, 851);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...mainNavigationOverrides(role: StoreRole.owner),
            activityLogRepositoryProvider.overrideWithValue(repo),
            currentUserIdProvider.overrideWithValue('owner-1'),
            currentRoleProvider.overrideWithValue(StoreRole.owner),
            cashierModeProvider.overrideWithValue(false),
            canProvider(Perm.reportsView).overrideWithValue(true),
            canProvider(Perm.staffManage).overrideWithValue(false),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const ActivityLogScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final before = repo.calls;
      await tester.tap(find.byTooltip('Muat ulang'));
      await tester.pumpAndSettle();
      expect(repo.calls, greaterThan(before));
    });

    testWidgets('BusinessOverviewScreen tombol Muat ulang memicu refresh', (
      tester,
    ) async {
      final repo = _CountingOverviewRepo();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(393, 851);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...mainNavigationOverrides(role: StoreRole.owner),
            currentUserIdProvider.overrideWithValue('owner-1'),
            businessOverviewRepositoryProvider.overrideWithValue(repo),
            activityLogRepositoryProvider.overrideWithValue(
              _CountingActivityRepo(),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const BusinessOverviewScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final before = repo.calls;
      await tester.tap(find.byTooltip('Muat ulang'));
      await tester.pumpAndSettle();
      expect(repo.calls, greaterThan(before));
    });

    testWidgets('StockMovementScreen tombol Muat ulang memicu invalidate', (
      tester,
    ) async {
      var loads = 0;
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(393, 851);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...mainNavigationOverrides(
              role: StoreRole.owner,
              fakeProducts: false,
            ),
            productsProvider.overrideWith(_EmptyProducts.new),
            stockMovementsProvider.overrideWith((ref) async {
              loads++;
              return const <StockMovement>[];
            }),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const StockMovementScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final before = loads;
      await tester.tap(find.byTooltip('Muat ulang'));
      await tester.pumpAndSettle();
      expect(loads, greaterThan(before));
    });

    testWidgets('PurchaseListScreen tombol Muat ulang memicu refresh', (
      tester,
    ) async {
      final invoices = _CountingInvoices();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(393, 851);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...mainNavigationOverrides(role: StoreRole.owner),
            purchaseInvoicesProvider.overrideWith(() => invoices),
            suppliersProvider.overrideWith(_CountingSuppliers.new),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const PurchaseListScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Muat ulang'));
      await tester.pumpAndSettle();
      expect(invoices.refreshCalls, 1);
    });

    testWidgets('ManageAccessScreen tombol Muat ulang memicu refresh', (
      tester,
    ) async {
      final members = _CountingMembers();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(393, 851);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...mainNavigationOverrides(role: StoreRole.owner),
            storeMembersProvider.overrideWith(() => members),
            currentUserIdProvider.overrideWithValue('owner-1'),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const ManageAccessScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Muat ulang'));
      await tester.pumpAndSettle();
      expect(members.refreshCalls, 1);
    });

    testWidgets('StockOpnameListScreen tombol Muat ulang memicu refresh', (
      tester,
    ) async {
      final opnames = _CountingOpnameSessions();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(393, 851);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...mainNavigationOverrides(role: StoreRole.owner),
            stockOpnameSessionsProvider.overrideWith(() => opnames),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const StockOpnameListScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Muat ulang'));
      await tester.pumpAndSettle();
      expect(opnames.refreshCalls, 1);
    });

    testWidgets('StockOpnameDetailScreen tombol Muat ulang memicu invalidate', (
      tester,
    ) async {
      var detailLoads = 0;
      var itemLoads = 0;
      final session = StockOpnameSession(
        id: 'sess-1',
        storeId: 'store-a',
        sessionDate: DateTime(2026, 12, 4),
        status: 'draft',
        referenceNumber: 'OPN-001',
        createdBy: 'owner-1',
        createdAt: DateTime(2026, 12, 4, 8),
        updatedAt: DateTime(2026, 12, 4, 9),
      );
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(393, 851);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...mainNavigationOverrides(role: StoreRole.owner),
            stockOpnameSessionDetailProvider('sess-1').overrideWith((ref) async {
              detailLoads++;
              return session;
            }),
            stockOpnameItemsProvider('sess-1').overrideWith(
              () => _CountingOpnameItems('sess-1', () => itemLoads++),
            ),
            stockOpnameSessionSummaryProvider('sess-1').overrideWith(
              (ref) async => {
                'total_items': 0,
                'counted_items': 0,
                'uncounted_items': 0,
                'items_with_discrepancy': 0,
                'total_surplus': 0,
                'total_deficit': 0,
              },
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const StockOpnameDetailScreen(sessionId: 'sess-1'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final dBefore = detailLoads;
      final iBefore = itemLoads;
      await tester.tap(find.byTooltip('Muat ulang'));
      await tester.pumpAndSettle();
      expect(detailLoads, greaterThan(dBefore));
      expect(itemLoads, greaterThan(iBefore));
    });

    testWidgets('CashierDashboardView tombol Muat ulang memicu onRefresh', (
      tester,
    ) async {
      var refreshed = 0;
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(393, 851);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...mainNavigationOverrides(
              role: StoreRole.cashier,
              fakeRegister: false,
              fakeSales: false,
            ),
            cashRegisterStatusProvider.overrideWithValue(
              const CashRegisterStatus(CashRegisterMode.closed),
            ),
            recentTransactionsProvider.overrideWith((ref) async => const []),
            currentUserIdProvider.overrideWithValue('cashier-1'),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: CashierDashboardView(
              onRefresh: () async => refreshed++,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Muat ulang'));
      await tester.pumpAndSettle();
      expect(refreshed, 1);
    });
  });
}
