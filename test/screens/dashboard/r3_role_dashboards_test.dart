import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/cash_shift/models/cash_shift.dart';
import 'package:etoong/features/cash_shift/providers/cash_register_status_provider.dart';
import 'package:etoong/features/cash_shift/providers/cash_shift_providers.dart';
import 'package:etoong/features/purchasing/models/purchase_invoice.dart';
import 'package:etoong/features/purchasing/models/supplier.dart';
import 'package:etoong/features/purchasing/providers/purchasing_providers.dart';
import 'package:etoong/models/product.dart';
import 'package:etoong/models/profile.dart';
import 'package:etoong/models/register.dart';
import 'package:etoong/models/stock_movement.dart';
import 'package:etoong/models/stock_opname_session.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/models/transaction.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/connectivity_provider.dart';
import 'package:etoong/providers/inventory_provider.dart';
import 'package:etoong/providers/product_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/providers/stock_opname_provider.dart';
import 'package:etoong/providers/transaction_provider.dart';
import 'package:etoong/screens/dashboard/dashboard_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';

class _FakeAccessNotifier extends StoreAccessNotifier {
  _FakeAccessNotifier(this.role);

  final String role;

  @override
  Future<StoreAccess> build() async =>
      StoreAccess(role: role, permissions: Perm.rolePermissions[role]!.toSet());
}

class _FakeSettingsNotifier extends SettingsNotifier {
  @override
  SettingsState build() => SettingsState.initial().copyWith(
    storeId: 'store-a',
    storeName: 'Outlet Utama',
    isLoaded: true,
  );
}

class _FakeProductsNotifier extends ProductsNotifier {
  _FakeProductsNotifier(this.items);

  final List<Product> items;

  @override
  Future<List<Product>> build() async => items;
}

class _FakePurchasesNotifier extends PurchaseInvoicesNotifier {
  _FakePurchasesNotifier(this.items);

  final List<PurchaseInvoice> items;

  @override
  Future<List<PurchaseInvoice>> build() async => items;
}

class _FakeOpnameNotifier extends StockOpnameSessionsNotifier {
  _FakeOpnameNotifier(this.items);

  final List<StockOpnameSession> items;

  @override
  Future<List<StockOpnameSession>> build() async => items;
}

class _SpyActiveShiftNotifier extends ActiveShiftNotifier {
  int buildCalls = 0;

  @override
  Future<CashShift?> build() async {
    buildCalls++;
    return null;
  }
}

List<Product> _sampleProducts() => [
  Product(
    id: 'p-low',
    name: 'Gula Aren 1kg',
    category: 'Bahan',
    price: 35000,
    currentStock: 2,
    minStock: 10,
    trackStock: true,
    isActive: true,
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
  ),
  Product(
    id: 'p-ok',
    name: 'Kopi Tubruk',
    category: 'Minuman',
    price: 12000,
    currentStock: 25,
    minStock: 5,
    trackStock: true,
    isActive: true,
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
  ),
];

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  testWidgets('Beranda Kasir menampilkan status laci, penjualan saya, transaksi saya, dan Buka/Tutup Kasir (K48)', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final reg = const Register(
      id: 'reg-1',
      storeId: 'store-a',
      code: 'KSR-01',
      name: 'Kasir Depan',
      isActive: true,
    );
    final openShift = CashShift(
      id: 'shift-1',
      storeId: 'store-a',
      registerId: 'reg-1',
      shiftNumber: 'SHF-001',
      status: 'open',
      openingCash: 100000,
      openedBy: 'user-kasir',
      openedAt: DateTime.utc(2026, 12, 1, 1, 0),
    );

    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          storeAccessProvider.overrideWith(
            () => _FakeAccessNotifier(StoreRole.cashier),
          ),
          settingsProvider.overrideWith(_FakeSettingsNotifier.new),
          productsProvider.overrideWith(
            () => _FakeProductsNotifier(_sampleProducts()),
          ),
          currentUserProvider.overrideWith((_) => null),
          currentUserIdProvider.overrideWithValue('user-kasir'),
          profileProvider.overrideWith(
            (_) async => Profile(
              id: 'user-kasir',
              fullName: 'Siti Kasir',
              email: '',
              createdAt: DateTime(2026),
            ),
          ),
          isOfflineProvider.overrideWithValue(false),
          cashRegisterStatusProvider.overrideWithValue(
            CashRegisterStatus(
              CashRegisterMode.closed,
              register: reg,
            ),
          ),
          todayStatsProvider.overrideWith(
            (_) async => {'total': 240000, 'count': 2, 'voidedCount': 0},
          ),
          recentTransactionsProvider.overrideWith(
            (_) async => [
              Transaction(
                id: 'tx-mine',
                invoiceNumber: 'INV-KSR-1',
                totalAmount: 140000,
                paymentMethod: 'cash',
                cashierId: 'user-kasir',
                createdAt: DateTime(2026, 12, 1, 9, 0),
              ),
              Transaction(
                id: 'tx-other',
                invoiceNumber: 'INV-OTHER-9',
                totalAmount: 999000,
                paymentMethod: 'qris',
                cashierId: 'user-lain',
                createdAt: DateTime(2026, 12, 1, 8, 45),
              ),
            ],
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const DashboardScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Beranda Kasir'), findsOneWidget);
    expect(find.text('Kasir belum dibuka'), findsOneWidget);
    expect(find.text('Buka Kasir'), findsOneWidget);
    expect(find.text('Buka Kasir POS'), findsOneWidget);
    expect(find.text('Penjualan saya hari ini'), findsOneWidget);
    expect(find.text('Rp 240.000'), findsOneWidget);
    expect(find.text('2 transaksi'), findsOneWidget);
    expect(find.text('INV-KSR-1'), findsOneWidget);
    expect(find.text('INV-OTHER-9'), findsNothing);
    expect(find.text('Total Pengeluaran'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          storeAccessProvider.overrideWith(
            () => _FakeAccessNotifier(StoreRole.cashier),
          ),
          settingsProvider.overrideWith(_FakeSettingsNotifier.new),
          productsProvider.overrideWith(
            () => _FakeProductsNotifier(_sampleProducts()),
          ),
          currentUserProvider.overrideWith((_) => null),
          currentUserIdProvider.overrideWithValue('user-kasir'),
          profileProvider.overrideWith((_) async => null),
          isOfflineProvider.overrideWithValue(false),
          cashRegisterStatusProvider.overrideWithValue(
            CashRegisterStatus(
              CashRegisterMode.open,
              register: reg,
              shift: openShift,
            ),
          ),
          todayStatsProvider.overrideWith((_) async => {'total': 0, 'count': 0}),
          recentTransactionsProvider.overrideWith((_) async => const []),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const DashboardScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Tutup Kasir'), findsOneWidget);
    expect(find.text('Belum ada transaksi saya hari ini.'), findsOneWidget);
  });

  testWidgets('Beranda Gudang menampilkan stok menipis, pembelian menunggu, opname, mutasi tanpa kartu penjualan (K49)', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    var salesCalled = false;
    final activeShiftSpy = _SpyActiveShiftNotifier();

    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          storeAccessProvider.overrideWith(
            () => _FakeAccessNotifier(StoreRole.warehouse),
          ),
          settingsProvider.overrideWith(_FakeSettingsNotifier.new),
          productsProvider.overrideWith(
            () => _FakeProductsNotifier(_sampleProducts()),
          ),
          activeShiftProvider.overrideWith(() => activeShiftSpy),
          todayStatsProvider.overrideWith((_) async {
            salesCalled = true;
            return {'total': 9999999, 'count': 99};
          }),
          purchaseInvoicesProvider.overrideWith(
            () => _FakePurchasesNotifier([
              PurchaseInvoice(
                id: 'inv-1',
                invoiceNumber: 'PB-001',
                supplierId: 'sup-1',
                invoiceDate: DateTime(2026, 12, 1),
                status: 'partial',
                createdAt: DateTime(2026, 12, 1),
                supplier: const Supplier(
                  id: 'sup-1',
                  name: 'PT Sumber Bahan',
                ),
              ),
              PurchaseInvoice(
                id: 'inv-done',
                invoiceNumber: 'PB-DONE',
                supplierId: 'sup-1',
                invoiceDate: DateTime(2026, 11, 29),
                status: 'received',
                createdAt: DateTime(2026, 11, 29),
              ),
            ]),
          ),
          stockOpnameSessionsProvider.overrideWith(
            () => _FakeOpnameNotifier([
              StockOpnameSession(
                id: 'op-1',
                storeId: 'store-a',
                sessionDate: DateTime(2026, 12, 1),
                status: 'review',
                referenceNumber: 'OPN-DEC-01',
                createdBy: 'user-wh',
                createdAt: DateTime(2026, 12, 1),
                updatedAt: DateTime(2026, 12, 1),
              ),
              StockOpnameSession(
                id: 'op-posted',
                storeId: 'store-a',
                sessionDate: DateTime(2026, 11, 25),
                status: 'posted',
                referenceNumber: 'OPN-OLD',
                createdBy: 'user-wh',
                createdAt: DateTime(2026, 11, 25),
                updatedAt: DateTime(2026, 11, 25),
              ),
            ]),
          ),
          stockMovementsProvider.overrideWith(
            (_) async => [
              StockMovement(
                id: 'mv-1',
                storeId: 'store-a',
                productId: 'p-low',
                productName: 'Gula Aren 1kg',
                movementType: 'purchase_receipt',
                quantityDelta: 12,
                balanceAfter: 14,
                occurredAt: DateTime(2026, 12, 1, 9, 15),
              ),
            ],
          ),
          currentUserProvider.overrideWith((_) => null),
          isOfflineProvider.overrideWithValue(false),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const DashboardScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Beranda Gudang'), findsOneWidget);
    expect(find.text('Gula Aren 1kg'), findsWidgets);
    expect(find.text('Stok 2 / min 10'), findsOneWidget);
    expect(find.text('PB-001'), findsOneWidget);
    expect(find.text('PB-DONE'), findsNothing);
    expect(find.text('OPN-DEC-01'), findsOneWidget);
    expect(find.text('OPN-OLD'), findsNothing);
    expect(find.text('Menunggu review'), findsOneWidget);
    expect(find.text('+12'), findsOneWidget);

    expect(find.textContaining('Penjualan'), findsNothing);
    expect(find.text('Buka Kasir POS'), findsNothing);
    expect(salesCalled, isFalse);
    expect(activeShiftSpy.buildCalls, 0);
  });
}
