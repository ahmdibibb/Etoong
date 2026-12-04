import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/cash_shift/models/cash_shift.dart';
import 'package:etoong/features/cash_shift/providers/cash_register_status_provider.dart';
import 'package:etoong/features/cash_shift/providers/cash_shift_providers.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/purchasing/models/purchase_invoice.dart';
import 'package:etoong/features/purchasing/models/supplier.dart';
import 'package:etoong/features/purchasing/providers/purchasing_providers.dart';
import 'package:etoong/features/rekap_kas/providers/rekap_kas_providers.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/models/product.dart';
import 'package:etoong/models/profile.dart';
import 'package:etoong/models/register.dart';
import 'package:etoong/models/stock_movement.dart';
import 'package:etoong/models/stock_opname_session.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/models/transaction.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/branch_provider.dart';
import 'package:etoong/providers/connectivity_provider.dart';
import 'package:etoong/providers/inventory_provider.dart';
import 'package:etoong/providers/product_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/register_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/providers/stock_opname_provider.dart';
import 'package:etoong/providers/transaction_provider.dart';
import 'package:etoong/providers/workspace_provider.dart';
import 'package:etoong/screens/dashboard/dashboard_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../support/main_navigation_fixtures.dart';

const _viewports = [
  Size(360, 800),
  Size(393, 851),
  Size(1024, 720),
  Size(1280, 800),
];

class _Access extends StoreAccessNotifier {
  _Access(this.role);

  final String role;

  @override
  Future<StoreAccess> build() async =>
      StoreAccess(role: role, permissions: Perm.rolePermissions[role]!.toSet());
}

class _Settings extends SettingsNotifier {
  @override
  SettingsState build() => SettingsState.initial().copyWith(
    storeId: 'outlet',
    storeName: 'Outlet Utama',
    isLoaded: true,
  );
}

class _Branches extends BranchesNotifier {
  @override
  Future<List<Branch>> build() async => navigationBranches(canManage: false);
}

class _Purchases extends PurchaseInvoicesNotifier {
  @override
  Future<List<PurchaseInvoice>> build() async => [
    PurchaseInvoice(
      id: 'inv-1',
      invoiceNumber: 'PB-2026-001',
      supplierId: 'sup-1',
      invoiceDate: DateTime(2026, 12, 1),
      status: 'partial',
      createdAt: DateTime(2026, 12, 1),
      supplier: const Supplier(
        id: 'sup-1',
        name: 'Distributor Kopi Nusantara Mandiri',
      ),
    ),
  ];
}

class _Opnames extends StockOpnameSessionsNotifier {
  @override
  Future<List<StockOpnameSession>> build() async => [
    StockOpnameSession(
      id: 'op-1',
      storeId: 'outlet',
      sessionDate: DateTime(2026, 12, 1),
      status: 'review',
      referenceNumber: 'OPN-DEC-001',
      createdBy: 'wh-1',
      createdAt: DateTime(2026, 12, 1),
      updatedAt: DateTime(2026, 12, 1),
    ),
  ];
}

class _Products extends ProductsNotifier {
  _Products(this.items);

  final List<Product> items;

  @override
  Future<List<Product>> build() async => items;
}

class _ActiveShift extends ActiveShiftNotifier {
  @override
  Future<CashShift?> build() async => null;
}

class _ShiftHistory extends ShiftHistoryNotifier {
  @override
  Future<List<CashShift>> build() async => const [];
}

List<Product> _lowStockProducts() => [
  Product(
    id: 'p-1',
    name: 'Biji Kopi Arabika Gayo Wash 1kg',
    category: 'Bahan Baku',
    price: 185000,
    currentStock: 1,
    minStock: 8,
    trackStock: true,
    isActive: true,
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
  ),
];

List<Override> _baseOverrides({
  required String role,
  String userId = 'user-1',
}) => [
  currentUserProvider.overrideWith((_) => null),
  currentUserIdProvider.overrideWithValue(userId),
  profileProvider.overrideWith(
    (_) => Profile(
      id: userId,
      fullName: employeeName,
      email: 'user@example.test',
      createdAt: DateTime(2026),
    ),
  ),
  settingsProvider.overrideWith(_Settings.new),
  branchesProvider.overrideWith(_Branches.new),
  storeAccessProvider.overrideWith(() => _Access(role)),
  deviceTokenProvider.overrideWith((_) => null),
  isOfflineProvider.overrideWithValue(false),
  productsProvider.overrideWith(() => _Products(_lowStockProducts())),
  todaySummaryProvider.overrideWithValue(
    AsyncError(StateError('Ringkasan tidak tersedia'), StackTrace.empty),
  ),
];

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

  for (final size in _viewports) {
    for (final scale in [1.0, 1.3, 1.5, 2.0]) {
      testWidgets(
        'Beranda Kasir tanpa overflow ${size.width}x${size.height} x $scale',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);

          const reg = Register(
            id: 'reg-1',
            storeId: 'outlet',
            code: 'KSR-01',
            name: 'Meja Kasir Utama',
            isActive: true,
          );
          final shift = CashShift(
            id: 'shf-1',
            storeId: 'outlet',
            registerId: 'reg-1',
            shiftNumber: 'SHF-1',
            status: 'open',
            openingCash: 150000,
            openedBy: 'kasir-1',
            openedAt: DateTime.utc(2026, 12, 1, 1, 0),
          );

          await tester.pumpWidget(
            ProviderScope(
              retry: (_, _) => null,
              overrides: [
                ..._baseOverrides(role: StoreRole.cashier, userId: 'kasir-1'),
                activeShiftProvider.overrideWith(_ActiveShift.new),
                shiftHistoryProvider.overrideWith(_ShiftHistory.new),
                authorizedRegistersProvider.overrideWith((_) => [reg]),
                cashRegisterStatusProvider.overrideWithValue(
                  CashRegisterStatus(
                    CashRegisterMode.open,
                    register: reg,
                    shift: shift,
                  ),
                ),
                todayStatsProvider.overrideWith(
                  (_) async => {'total': 420000, 'count': 5, 'voidedCount': 1},
                ),
                recentTransactionsProvider.overrideWith(
                  (_) async => [
                    Transaction(
                      id: 'tx-1',
                      invoiceNumber: 'INV-KSR-001',
                      totalAmount: 85000,
                      paymentMethod: 'cash',
                      cashierId: 'kasir-1',
                      createdAt: DateTime(2026, 12, 1, 9, 10),
                    ),
                  ],
                ),
              ],
              child: MaterialApp(
                theme: AppTheme.lightTheme,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!,
                ),
                home: const DashboardScreen(),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expect(find.text('Beranda Kasir'), findsOneWidget);
          if (size.shortestSide < 600) {
            _expectTarget(tester, find.byTooltip('Buka menu'));
          } else {
            expect(find.byTooltip('Buka menu'), findsNothing);
          }
          _expectTarget(tester, find.byTooltip('Muat ulang'));
          _expectTarget(
            tester,
            find.widgetWithText(FilledButton, 'Buka Kasir POS'),
          );
          _expectTarget(
            tester,
            find.widgetWithText(OutlinedButton, 'Tutup Kasir'),
          );
        },
      );

      testWidgets(
        'Beranda Gudang tanpa overflow ${size.width}x${size.height} x $scale',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);

          await tester.pumpWidget(
            ProviderScope(
              retry: (_, _) => null,
              overrides: [
                ..._baseOverrides(role: StoreRole.warehouse),
                purchaseInvoicesProvider.overrideWith(_Purchases.new),
                stockOpnameSessionsProvider.overrideWith(_Opnames.new),
                stockMovementsProvider.overrideWith(
                  (_) async => [
                    StockMovement(
                      id: 'mv-1',
                      storeId: 'outlet',
                      productId: 'p-1',
                      productName: 'Biji Kopi Arabika Gayo Wash 1kg',
                      movementType: 'purchase_receipt',
                      quantityDelta: 10,
                      balanceAfter: 11,
                      occurredAt: DateTime(2026, 12, 1, 9, 0),
                    ),
                  ],
                ),
              ],
              child: MaterialApp(
                theme: AppTheme.lightTheme,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!,
                ),
                home: const DashboardScreen(),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expect(find.text('Beranda Gudang'), findsOneWidget);
          if (size.shortestSide < 600) {
            _expectTarget(tester, find.byTooltip('Buka menu'));
          } else {
            expect(find.byTooltip('Buka menu'), findsNothing);
          }
          _expectTarget(tester, find.byTooltip('Muat ulang'));
          _expectTarget(
            tester,
            find.widgetWithText(TextButton, 'Lihat Produk'),
          );
        },
      );

      for (final role in [StoreRole.manager, StoreRole.owner]) {
        testWidgets(
          'Beranda $role outlet tanpa overflow ${size.width}x${size.height} x $scale',
          (tester) async {
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.reset);

            await tester.pumpWidget(
              ProviderScope(
                retry: (_, _) => null,
                overrides: [
                  ..._baseOverrides(role: role),
                  workspaceProvider.overrideWith(
                    () => WorkspaceNotifier(OwnerWorkspace.outlet),
                  ),
                  activeShiftProvider.overrideWith(_ActiveShift.new),
                  shiftHistoryProvider.overrideWith(_ShiftHistory.new),
                  authorizedRegistersProvider.overrideWith((_) => const []),
                  cashRegisterStatusProvider.overrideWithValue(
                    const CashRegisterStatus(CashRegisterMode.open),
                  ),
                  todayStatsProvider.overrideWith(
                    (_) async => const {'count': 0, 'total': 0},
                  ),
                  recentTransactionsProvider.overrideWith(
                    (_) async => const [],
                  ),
                  dailySalesProvider.overrideWith((_) async => const []),
                  openShiftsOverviewProvider.overrideWith(
                    (_, _) async => const [],
                  ),
                ],
                child: MaterialApp(
                  theme: AppTheme.lightTheme,
                  builder: (context, child) => MediaQuery(
                    data: MediaQuery.of(
                      context,
                    ).copyWith(textScaler: TextScaler.linear(scale)),
                    child: child!,
                  ),
                  home: const DashboardScreen(),
                ),
              ),
            );
            await tester.pumpAndSettle();

            expect(tester.takeException(), isNull);
            expect(find.text('Penjualan Bersih Hari Ini'), findsOneWidget);
            final screens = ProviderScope.containerOf(
              tester.element(find.byType(DashboardScreen)),
            );
            expect(
              screens.read(effectiveWorkspaceProvider),
              OwnerWorkspace.outlet,
            );
          },
        );
      }
    }
  }
}
