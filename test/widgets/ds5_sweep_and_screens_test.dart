import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/activity_log/models/activity_log_entry.dart';
import 'package:etoong/features/activity_log/providers/activity_log_provider.dart';
import 'package:etoong/features/activity_log/repositories/activity_log_repository.dart';
import 'package:etoong/features/activity_log/screens/activity_log_screen.dart';
import 'package:etoong/features/branches/screens/branch_management_screen.dart';
import 'package:etoong/features/business_overview/models/business_overview.dart';
import 'package:etoong/features/business_overview/providers/business_overview_provider.dart';
import 'package:etoong/features/business_overview/repositories/business_overview_repository.dart';
import 'package:etoong/features/business_overview/screens/business_overview_screen.dart';
import 'package:etoong/features/cash_shift/models/cash_shift.dart';
import 'package:etoong/features/cash_shift/models/cash_shift_report.dart';
import 'package:etoong/features/cash_shift/providers/cash_shift_providers.dart';
import 'package:etoong/features/cash_shift/repositories/cash_shift_repository.dart';
import 'package:etoong/features/devices/models/device_models.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/devices/screens/device_settings_screen.dart';
import 'package:etoong/features/employees/models/team_member.dart';
import 'package:etoong/features/employees/providers/team_providers.dart';
import 'package:etoong/features/employees/screens/team_screen.dart';
import 'package:etoong/features/employees/widgets/team_member_tile.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/models/financial_report.dart';
import 'package:etoong/models/product.dart';
import 'package:etoong/models/product_category.dart';
import 'package:etoong/models/register.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/branch_provider.dart';
import 'package:etoong/providers/connectivity_provider.dart';
import 'package:etoong/providers/product_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/register_provider.dart';
import 'package:etoong/providers/report_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/providers/transaction_provider.dart';
import 'package:etoong/providers/workspace_provider.dart';
import 'package:etoong/screens/dashboard/all_transactions_screen.dart';
import 'package:etoong/screens/pos/pos_screen.dart';
import 'package:etoong/screens/products/manage_product_categories_screen.dart';
import 'package:etoong/screens/products/product_list_screen.dart';
import 'package:etoong/screens/reports/report_screen.dart';
import 'package:etoong/screens/reports/widgets/close_report_history_tile.dart';
import 'package:etoong/screens/settings/settings_screen.dart';
import 'package:etoong/widgets/app_badge.dart';
import 'package:etoong/widgets/app_drawer.dart';
import 'package:etoong/widgets/tablet_side_menu.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../support/main_navigation_fixtures.dart';

const _sizes = <Size>[
  Size(360, 800),
  Size(393, 851),
  Size(1024, 720),
  Size(1280, 800),
];
const _scales = <double>[1.0, 1.3, 1.5, 2.0];

class _OverviewRepo extends BusinessOverviewRepository {
  @override
  Future<BusinessOverview> fetchOverview({int days = 7}) async {
    final today = DateTime(2026, 12, 1);
    return BusinessOverview(
      generatedAt: DateTime.utc(2026, 12, 1, 9),
      days: days,
      totals: const BusinessOverviewTotals(
        netSalesToday: 3450000,
        transactionCountToday: 42,
        voidedCountToday: 1,
        voidedAmountToday: 25000,
        netSalesRange: 18500000,
        openShiftCount: 2,
        staleOpenShiftCount: 0,
        lowStockCount: 1,
      ),
      stores: [
        BusinessOverviewStore(
          storeId: 'outlet',
          name: 'Cabang Pusat',
          netSalesToday: 1725000,
          transactionCountToday: 21,
          voidedCountToday: 0,
          voidedAmountToday: 0,
          netSalesRange: 9250000,
          daily: [
            BusinessOverviewDay(date: today, netSales: 1725000),
          ],
          openShiftCount: 1,
          staleOpenShiftCount: 0,
          lowStockCount: 0,
        ),
        BusinessOverviewStore(
          storeId: 'outlet-b',
          name: 'Cabang Barat',
          netSalesToday: 1725000,
          transactionCountToday: 21,
          voidedCountToday: 1,
          voidedAmountToday: 25000,
          netSalesRange: 9250000,
          daily: [
            BusinessOverviewDay(date: today, netSales: 1725000),
          ],
          openShiftCount: 1,
          staleOpenShiftCount: 0,
          lowStockCount: 1,
        ),
      ],
    );
  }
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
  }) async => [
    ActivityLogEntry(
      id: 'act-1',
      storeId: 'outlet',
      storeName: 'Cabang Pusat',
      actorId: 'emp-1',
      actorName: 'Budi Santoso',
      action: 'shift.opened',
      createdAt: DateTime.utc(2026, 12, 5, 2, 30),
    ),
  ];
}

class _ShiftRepository extends CashShiftRepository {
  @override
  Future<List<CashShiftReport>> fetchShiftReports({
    required List<String>? storeIds,
    required DateTime start,
    required DateTime end,
    CashShiftReport? before,
    required int limit,
  }) async => [
    CashShiftReport.fromJson({
      'shift_id': 'shift-1',
      'store_id': 'outlet-b',
      'store_name': 'Cabang Barat',
      'register_id': 'reg-1',
      'register_code': 'K01',
      'opened_by_name': 'Budi Santoso',
      'opened_at': '2026-12-05T01:00:00Z',
      'status': 'open',
      'is_stale': false,
      'opening_cash': 100000,
    }),
  ];

  @override
  Future<CashShift> fetchSummary(String shiftId) async => CashShift(
    id: shiftId,
    storeId: 'outlet-b',
    registerId: 'reg-1',
    shiftNumber: 'S1',
    status: 'open',
    openingCash: 100000,
    openedBy: 'user-1',
    openedAt: DateTime.utc(2026, 12, 5, 1),
  );
}

class _TeamNotifier extends TeamListNotifier {
  @override
  Future<List<TeamMember>> build() async => const [
    TeamMember(
      employeeId: 'emp-1',
      userId: 'user-1',
      name: 'Budi Santoso',
      role: StoreRole.cashier,
      branchNames: ['Cabang Pusat'],
      branchIds: ['outlet'],
      isActive: true,
      status: 'active',
      isInternal: true,
      hasAccount: true,
      homeStoreId: 'outlet',
      employeeNumber: '001',
    ),
    TeamMember(
      employeeId: 'emp-2',
      userId: null,
      name: 'Siti Aminah',
      role: StoreRole.warehouse,
      branchNames: ['Cabang Pusat'],
      branchIds: ['outlet'],
      isActive: false,
      status: 'inactive',
      isInternal: true,
      hasAccount: false,
      homeStoreId: 'outlet',
    ),
  ];
}

class _CategoriesNotifier extends ProductCategoriesNotifier {
  @override
  Future<List<ProductCategory>> build() async => const [
    ProductCategory(
      id: 'cat-1',
      name: 'Minuman',
      isActive: true,
      productCount: 4,
    ),
    ProductCategory(
      id: 'cat-2',
      name: 'Arsip',
      isActive: false,
      productCount: 0,
    ),
  ];
}

class _ProductsListNotifier extends ProductsNotifier {
  @override
  Future<List<Product>> build() async {
    final now = DateTime.utc(2026, 12, 1);
    return [
      Product(
        id: 'p-1',
        name: 'Kopi Tubruk',
        category: 'Minuman',
        price: 12000,
        currentStock: 10,
        trackStock: true,
        createdAt: now,
        updatedAt: now,
      ),
    ];
  }
}

class _SettingsOverride extends SettingsNotifier {
  @override
  SettingsState build() =>
      SettingsState.initial().copyWith(storeName: 'Cabang Pusat', isLoaded: true);
}

class _BranchesOverride extends BranchesNotifier {
  @override
  Future<List<Branch>> build() async => navigationBranches();
}

class _AccessOverride extends StoreAccessNotifier {
  _AccessOverride(this.role);
  final String role;

  @override
  Future<StoreAccess> build() async => navigationAccess(role);
}

class _EmptyActiveShift extends ActiveShiftNotifier {
  @override
  Future<CashShift?> build() async => null;
}

class _EmptyShiftHistory extends ShiftHistoryNotifier {
  @override
  Future<List<CashShift>> build() async => const [];
}

class _RegistersNotifier extends RegisterManagementNotifier {
  @override
  Future<List<Register>> build() async => const [
    Register(
      id: 'reg-1',
      storeId: 'outlet',
      code: 'K01',
      name: 'Kasir 1',
      isActive: true,
    ),
  ];
}

Widget _wrapTest({
  required Widget child,
  List<dynamic> overrides = const [],
  double scale = 1.0,
}) {
  return ProviderScope(
    key: UniqueKey(),
    retry: (_, _) => null,
    overrides: [...overrides],
    child: MaterialApp(
      theme: AppTheme.lightTheme,
      builder: (context, inner) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
        child: inner!,
      ),
      home: child,
    ),
  );
}

void _expectTonalMasukOutletStyle(WidgetTester tester, Finder buttonFinder) {
  final material = tester.widget<Material>(
    find.descendant(of: buttonFinder, matching: find.byType(Material)).first,
  );
  expect(material.color, AppColors.accentSurface);
  expect(material.elevation, 0);
  expect(
    material.shape,
    const RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(AppTheme.radiusMd)),
    ),
  );
  final textElement = tester.element(
    find.descendant(of: buttonFinder, matching: find.text('Masuk outlet')).first,
  );
  expect(DefaultTextStyle.of(textElement).style.color, AppColors.primary);

  final materialRect = tester.getRect(
    find.descendant(of: buttonFinder, matching: find.byType(Material)).first,
  );
  expect(materialRect.height, closeTo(44, 0.5));
  final targetRect = tester.getRect(buttonFinder);
  expect(targetRect.height, greaterThanOrEqualTo(48));
  expect(targetRect.width, greaterThanOrEqualTo(48));
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  group('DS-5 5-1 tombol tonal Masuk outlet', () {
    testWidgets('BusinessOverviewScreen memakai button-tonal DS-5 pada kartu cabang dan dialog', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 800);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        _wrapTest(
          overrides: [
            ...mainNavigationOverrides(role: StoreRole.owner),
            currentUserIdProvider.overrideWithValue('owner-1'),
            businessOverviewRepositoryProvider.overrideWithValue(_OverviewRepo()),
            businessFinancialReportProvider.overrideWith(
              (_, _) async => FinancialReport.fromJson({
                'totals': {'net_sales': 3450000, 'transaction_count': 42},
              }),
            ),
            activityLogRepositoryProvider.overrideWithValue(_ActivityRepo()),
            teamListProvider.overrideWith(_TeamNotifier.new),
          ],
          child: const BusinessOverviewScreen(),
        ),
      );
      await tester.pumpAndSettle();

      final cardButton = find.widgetWithText(FilledButton, 'Masuk outlet').first;
      await tester.ensureVisible(cardButton);
      await tester.pumpAndSettle();
      _expectTonalMasukOutletStyle(tester, cardButton);

      // Buka dialog konfirmasi Masuk outlet pada cabang bukan aktif.
      final secondCardButton = find.widgetWithText(FilledButton, 'Masuk outlet').last;
      await tester.ensureVisible(secondCardButton);
      await tester.pumpAndSettle();
      await tester.tap(secondCardButton);
      await tester.pumpAndSettle();

      final dialogButton = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, 'Masuk outlet'),
      );
      expect(dialogButton, findsOneWidget);
      _expectTonalMasukOutletStyle(tester, dialogButton);
    });

    testWidgets('ReportScreen dialog Masuk outlet memakai button-tonal DS-5', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(393, 851);
      addTearDown(tester.view.reset);

      final report = FinancialReport.fromJson({
        'totals': {'net_sales': 500000, 'transaction_count': 5},
        'payment_methods': [
          {
            'method': 'Cash',
            'count': 5,
            'net_sales': 500000,
            'tax': 0,
            'gross': 500000,
          },
        ],
      });

      await tester.pumpWidget(
        _wrapTest(
          overrides: [
            currentUserProvider.overrideWithValue(null),
            currentUserIdProvider.overrideWithValue(null),
            cashierModeProvider.overrideWithValue(false),
            workspaceProvider.overrideWith(
              () => WorkspaceNotifier(OwnerWorkspace.pusat),
            ),
            authStateProvider.overrideWith(
              (_) => const Stream<AuthState>.empty(),
            ),
            isOfflineProvider.overrideWithValue(false),
            settingsProvider.overrideWith(() => _SettingsOverride()),
            branchesProvider.overrideWith(() => _BranchesOverride()),
            storeAccessProvider.overrideWith(
              () => _AccessOverride(StoreRole.owner),
            ),
            activeShiftProvider.overrideWith(_EmptyActiveShift.new),
            authorizedRegistersProvider.overrideWith((_) async => const []),
            shiftHistoryProvider.overrideWith(_EmptyShiftHistory.new),
            reportDataProvider.overrideWith((_) async => report),
            cashShiftRepositoryProvider.overrideWithValue(_ShiftRepository()),
            reportTransactionsProvider.overrideWith((_) async => const []),
          ],
          child: const ReportScreen(),
        ),
      );
      await tester.pumpAndSettle();

      final shiftTile = find.byType(CloseReportHistoryTile).first;
      await tester.ensureVisible(shiftTile);
      await tester.pumpAndSettle();
      await tester.tap(shiftTile);
      await tester.pumpAndSettle();

      final dialogBtn = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, 'Masuk outlet'),
      );
      expect(dialogBtn, findsOneWidget);
      _expectTonalMasukOutletStyle(tester, dialogBtn);
    });
  });

  group('DS-5 5-2 Karyawan & 5-3 FilterChip/ChoiceChip', () {
    testWidgets('TeamScreen tombol Tambah Karyawan ringkas di HP, kartu datar r12 & AppBadge', (
      tester,
    ) async {
      for (final scale in [1.0, 2.0]) {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(360, 800);
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          _wrapTest(
            scale: scale,
            overrides: [
              ...mainNavigationOverrides(role: StoreRole.owner),
              teamListProvider.overrideWith(_TeamNotifier.new),
            ],
            child: const TeamScreen(),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final addBtn = find.byKey(const Key('team-add'));
        expect(addBtn, findsOneWidget);
        final addSize = tester.getSize(addBtn);
        expect(addSize.width, lessThan(scale > 1.0 ? 328 : 220));
        expect(addSize.height, greaterThanOrEqualTo(48));
        final addMaterial = tester.widget<Material>(
          find.descendant(of: addBtn, matching: find.byType(Material)).first,
        );
        expect(
          addMaterial.shape,
          const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(AppTheme.radiusMd)),
          ),
        );

        final tile = find.byType(TeamMemberTile).first;
        final tileContainer = tester.widget<Container>(
          find.descendant(of: tile, matching: find.byType(Container)).first,
        );
        final dec = tileContainer.decoration! as BoxDecoration;
        expect(dec.borderRadius, BorderRadius.circular(AppTheme.radiusLg));
        expect(dec.boxShadow, anyOf(isNull, isEmpty));

        expect(
          find.descendant(of: tile, matching: find.byType(AppBadge)),
          findsAtLeastNWidgets(2),
        );
      }
    });

    testWidgets('PosScreen & screen filter chips mengikuti ChipThemeData DS-1 tanpa override lokal', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(393, 851);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        _wrapTest(
          overrides: [
            ...mainNavigationOverrides(
              role: StoreRole.cashier,
              fakeProducts: false,
              sessionUser: (_) => const User(
                id: 'kasir-1',
                appMetadata: {},
                userMetadata: {},
                aud: 'authenticated',
                createdAt: '2026-01-15T00:00:00Z',
              ),
            ),
            currentUserIdProvider.overrideWithValue('kasir-1'),
            productsProvider.overrideWith(_ProductsListNotifier.new),
            productCategoriesProvider.overrideWith(_CategoriesNotifier.new),
          ],
          child: const PosScreen(),
        ),
      );
      await tester.pumpAndSettle();

      final filterChips = tester.widgetList<FilterChip>(find.byType(FilterChip));
      expect(filterChips, isNotEmpty);
      for (final chip in filterChips) {
        expect(chip.backgroundColor, isNull);
        expect(chip.selectedColor, isNull);
        expect(chip.side, isNull);
        expect(chip.shape, isNull);
      }
    });
  });

  group('DS-5 5-4 layar pendukung datar r12', () {
    testWidgets('ActivityLog, ProductList, BranchManagement, DeviceSettings, Settings datar r12', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1024, 720);
      addTearDown(tester.view.reset);

      // 1. ActivityLogScreen (tablet sidebar)
      await tester.pumpWidget(
        _wrapTest(
          overrides: [
            ...mainNavigationOverrides(role: StoreRole.owner),
            currentUserIdProvider.overrideWithValue('owner-1'),
            activityLogRepositoryProvider.overrideWithValue(_ActivityRepo()),
            teamListProvider.overrideWith(_TeamNotifier.new),
          ],
          child: const ActivityLogScreen(),
        ),
      );
      await tester.pumpAndSettle();
      final sidebarContainer = tester.widget<Container>(
        find
            .descendant(
              of: find.byKey(const ValueKey('activity-tablet-filter-panel')),
              matching: find.byType(Container),
            )
            .first,
      );
      final sidebarDec = sidebarContainer.decoration! as BoxDecoration;
      expect(sidebarDec.borderRadius, BorderRadius.circular(AppTheme.radiusLg));
      expect(sidebarDec.boxShadow, anyOf(isNull, isEmpty));

      // 1b. ProductListScreen cards datar r12
      await tester.pumpWidget(
        _wrapTest(
          overrides: [
            ...mainNavigationOverrides(
              role: StoreRole.owner,
              fakeProducts: false,
            ),
            productsProvider.overrideWith(_ProductsListNotifier.new),
            productCategoriesProvider.overrideWith(_CategoriesNotifier.new),
          ],
          child: const ProductListScreen(),
        ),
      );
      await tester.pumpAndSettle();
      for (final container in tester.widgetList<Container>(
        find.byType(Container),
      )) {
        if (container.decoration case final BoxDecoration dec when dec.border != null && dec.color == Colors.white) {
          expect(dec.borderRadius, BorderRadius.circular(AppTheme.radiusLg));
          expect(dec.boxShadow, anyOf(isNull, isEmpty));
        }
      }

      // 2. BranchManagementScreen
      await tester.pumpWidget(
        _wrapTest(
          overrides: [...mainNavigationOverrides(role: StoreRole.owner)],
          child: const BranchManagementScreen(),
        ),
      );
      await tester.pumpAndSettle();
      for (final container in tester.widgetList<Container>(
        find.byType(Container),
      )) {
        if (container.decoration case final BoxDecoration dec when dec.color == AppColors.surface && dec.border != null) {
          expect(dec.borderRadius, BorderRadius.circular(AppTheme.radiusLg));
          expect(dec.boxShadow, anyOf(isNull, isEmpty));
        }
      }

      // 3. DeviceSettingsScreen
      await tester.pumpWidget(
        _wrapTest(
          overrides: [
            ...mainNavigationOverrides(role: StoreRole.owner),
            registeredDevicesProvider.overrideWith(
              (_) async => [
                RegisteredDevice(
                  id: 'dev-1',
                  storeId: 'outlet',
                  storeName: 'Cabang Pusat',
                  name: 'Tablet Kasir 1',
                  createdAt: DateTime.utc(2026, 12, 1),
                ),
              ],
            ),
            pairingCodesProvider.overrideWith((_, _) async => const []),
          ],
          child: const DeviceSettingsScreen(),
        ),
      );
      await tester.pumpAndSettle();
      for (final container in tester.widgetList<Container>(
        find.byType(Container),
      )) {
        if (container.decoration case final BoxDecoration dec when dec.color == AppColors.surface && dec.border != null) {
          expect(dec.borderRadius, BorderRadius.circular(AppTheme.radiusLg));
          expect(dec.boxShadow, anyOf(isNull, isEmpty));
        }
      }

      // 4. SettingsScreen surface uses radiusLg (12)
      await tester.pumpWidget(
        _wrapTest(
          overrides: [
            ...mainNavigationOverrides(role: StoreRole.owner),
            teamListProvider.overrideWith(_TeamNotifier.new),
            registerManagementProvider.overrideWith(_RegistersNotifier.new),
          ],
          child: const SettingsScreen(),
        ),
      );
      await tester.pumpAndSettle();
      final surface = tester.widget<Material>(
        find.byKey(const ValueKey('settings-surface')),
      );
      expect(
        surface.shape,
        const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppTheme.radiusLg)),
          side: BorderSide(color: AppColors.border),
        ),
      );
    });
  });

  group('DS-5 5-5 matriks 5 peran (4 ukuran x 4 skala)', () {
    final roleCases = [
      (name: 'Pemilik pusat', role: StoreRole.owner, workspace: OwnerWorkspace.pusat),
      (name: 'Pemilik outlet', role: StoreRole.owner, workspace: OwnerWorkspace.outlet),
      (name: 'Manajer', role: StoreRole.manager, workspace: OwnerWorkspace.outlet),
      (name: 'Kasir', role: StoreRole.cashier, workspace: OwnerWorkspace.outlet),
      (name: 'Gudang', role: StoreRole.warehouse, workspace: OwnerWorkspace.outlet),
    ];

    for (final rc in roleCases) {
      for (final size in _sizes) {
        for (final scale in _scales) {
          testWidgets(
            'Navigasi + layar ${rc.name} ${size.width.toInt()}x${size.height.toInt()} x $scale',
            (tester) async {
              tester.view.devicePixelRatio = 1;
              tester.view.physicalSize = size;
              addTearDown(tester.view.reset);

              final container = ProviderContainer(
                retry: (_, _) => null,
                overrides: [
                  ...mainNavigationOverrides(
                    role: rc.role,
                    fakeProducts: false,
                  ),
                  productsProvider.overrideWith(_ProductsListNotifier.new),
                  teamListProvider.overrideWith(_TeamNotifier.new),
                  productCategoriesProvider.overrideWith(_CategoriesNotifier.new),
                  filteredTransactionsProvider.overrideWith((_) => const []),
                ],
              );
              addTearDown(container.dispose);
              if (rc.workspace == OwnerWorkspace.outlet && rc.role == StoreRole.owner) {
                container.read(workspaceProvider.notifier).enterOutlet();
              }

              final child = switch (rc.role) {
                StoreRole.owner =>
                  rc.workspace == OwnerWorkspace.pusat
                      ? const BranchManagementScreen()
                      : const TeamScreen(),
                StoreRole.manager => const TeamScreen(),
                StoreRole.cashier => const AllTransactionsScreen(),
                StoreRole.warehouse => const ManageProductCategoriesScreen(),
                _ => const AllTransactionsScreen(),
              };

              await tester.pumpWidget(
                UncontrolledProviderScope(
                  container: container,
                  child: MaterialApp(
                    theme: AppTheme.lightTheme,
                    builder: (context, inner) => MediaQuery(
                      data: MediaQuery.of(context)
                          .copyWith(textScaler: TextScaler.linear(scale)),
                      child: inner!,
                    ),
                    home: size.width >= 600
                        ? Scaffold(
                            body: Row(
                              children: [
                                const TabletSideMenu(
                                  currentRoute: '/dashboard',
                                  expanded: true,
                                ),
                                Expanded(child: child),
                              ],
                            ),
                          )
                        : Scaffold(
                            drawer: const AppDrawer(currentRoute: '/dashboard'),
                            body: child,
                          ),
                  ),
                ),
              );
              await tester.pumpAndSettle();

              expect(tester.takeException(), isNull);
            },
          );
        }
      }
    }
  });
}
