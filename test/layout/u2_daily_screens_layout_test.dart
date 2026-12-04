import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/attendance/models/attendance_record.dart';
import 'package:etoong/features/attendance/models/employee.dart';
import 'package:etoong/features/attendance/providers/attendance_providers.dart';
import 'package:etoong/features/attendance/repositories/attendance_repository.dart';
import 'package:etoong/features/attendance/screens/attendance_screen.dart';
import 'package:etoong/features/cash_shift/providers/cash_register_status_provider.dart';
import 'package:etoong/features/inventory/screens/stock_movement_screen.dart';
import 'package:etoong/features/purchasing/models/purchase_invoice.dart';
import 'package:etoong/features/purchasing/models/supplier.dart';
import 'package:etoong/features/purchasing/providers/purchasing_providers.dart';
import 'package:etoong/features/purchasing/screens/purchase_list_screen.dart';
import 'package:etoong/features/rekap_kas/models/daily_expense.dart';
import 'package:etoong/features/rekap_kas/models/daily_summary.dart';
import 'package:etoong/features/rekap_kas/providers/rekap_kas_providers.dart';
import 'package:etoong/features/rekap_kas/repositories/rekap_kas_repository.dart';
import 'package:etoong/features/rekap_kas/screens/rekap_kas_screen.dart';
import 'package:etoong/features/stock_opname/screens/stock_opname_list_screen.dart';
import 'package:etoong/models/cart_item.dart';
import 'package:etoong/models/product.dart';
import 'package:etoong/models/stock_movement.dart';
import 'package:etoong/models/stock_opname_session.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/cart_provider.dart';
import 'package:etoong/providers/inventory_provider.dart';
import 'package:etoong/providers/product_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/stock_opname_provider.dart';
import 'package:etoong/screens/products/product_list_screen.dart';
import 'package:etoong/utils/date_range.dart';

const _viewports = <Size>[
  Size(360, 800),
  Size(393, 851),
  Size(1024, 720),
  Size(1280, 800),
];

const _scales = <double>[1.0, 1.3, 1.5, 2.0];

class _OwnerAccess extends StoreAccessNotifier {
  @override
  Future<StoreAccess> build() async => StoreAccess(
    role: StoreRole.owner,
    permissions: Perm.rolePermissions[StoreRole.owner]!.toSet(),
  );
}

class _Products extends ProductsNotifier {
  _Products(this.items);
  final List<Product> items;

  @override
  Future<List<Product>> build() async => items;
}

class _Invoices extends PurchaseInvoicesNotifier {
  _Invoices(this.items);
  final List<PurchaseInvoice> items;

  @override
  Future<List<PurchaseInvoice>> build() async => items;
}

class _Suppliers extends SuppliersNotifier {
  @override
  Future<List<Supplier>> build() async => const [];
}

class _Opnames extends StockOpnameSessionsNotifier {
  _Opnames(this.items);
  final List<StockOpnameSession> items;

  @override
  Future<List<StockOpnameSession>> build() async => items;
}

class _EmptyCart extends CartNotifier {
  @override
  List<CartItem> build() => const [];
}

class _FakeAttendanceRepo implements AttendanceRepository {
  _FakeAttendanceRepo(this.employees);
  final List<Employee> employees;

  @override
  Future<List<Employee>> getActiveEmployees() async => employees;

  @override
  Future<List<Employee>> getAllEmployees() async => employees;

  @override
  Future<AttendanceRecord?> getTodayRecord(String employeeId) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeRekapRepo implements RekapKasRepository {
  _FakeRekapRepo(this.summary);
  final DailySummary summary;

  @override
  Future<DailySummary> getDailySummary(DateTime date) async => summary;

  @override
  Future<List<DailyExpense>> getExpensesByDate(DateTime date) async =>
      summary.expenses;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void _expectTarget(WidgetTester tester, Finder finder) {
  final size = tester.getSize(finder);
  expect(size.width, greaterThanOrEqualTo(48), reason: 'width $finder');
  expect(size.height, greaterThanOrEqualTo(48), reason: 'height $finder');
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID', null);
  });

  final sampleProducts = [
    Product(
      id: 'p1',
      name: 'Kopi Susu Gula Aren Dingin Cup Besar',
      category: 'Minuman',
      price: 22000,
      currentStock: 12,
      trackStock: true,
      minStock: 4,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    ),
  ];

  final sampleInvoices = [
    PurchaseInvoice(
      id: 'inv-1',
      invoiceNumber: 'INV-2026-0001',
      supplierId: 'sup-1',
      invoiceDate: DateTime(2026, 12, 1),
      status: 'partial',
      totalAmount: 1500000,
      createdAt: DateTime(2026, 12, 1),
      supplier: const Supplier(id: 'sup-1', name: 'Pemasok Kopi Nusantara'),
    ),
    PurchaseInvoice(
      id: 'inv-2',
      invoiceNumber: 'INV-2026-0002',
      supplierId: 'sup-2',
      invoiceDate: DateTime(2026, 12, 2),
      status: 'received',
      totalAmount: 750000,
      createdAt: DateTime(2026, 12, 2),
      supplier: const Supplier(id: 'sup-2', name: 'Pemasok Susu Segar'),
    ),
  ];

  final sampleOpnames = [
    StockOpnameSession(
      id: 'op-1',
      storeId: 'st1',
      sessionDate: DateTime(2026, 12, 1),
      status: 'counting',
      referenceNumber: 'OPN-01',
      notes: 'Opname akhir bulan rak depan dan gudang',
      createdBy: 'u1',
      createdAt: DateTime(2026, 12, 1, 8),
      updatedAt: DateTime(2026, 12, 1, 9),
    ),
  ];

  final sampleMovements = [
    StockMovement(
      id: 'm1',
      storeId: 'st1',
      productId: 'p1',
      movementType: 'sale',
      quantityDelta: -2,
      balanceAfter: 10,
      occurredAt: DateTime(2026, 12, 1, 10),
      productName: 'Kopi Susu Gula Aren Dingin Cup Besar',
    ),
  ];

  final sampleEmployees = [
    Employee(
      id: 'e1',
      name: 'Sari Dewi Lestari',
      isActive: true,
      createdAt: DateTime(2026, 1, 1),
    ),
  ];

  final today = DateRange.nowJakarta();
  final sampleSummary = DailySummary(
    date: today,
    totalIncome: 500000,
    totalDiscount: 0,
    totalTax: 0,
    grossIncome: 500000,
    totalExpenses: 50000,
    netProfit: 450000,
    transactionCount: 5,
    drawerExpenses: 50000,
    nonDrawerExpenses: 0,
    cashRemaining: 450000,
    expenses: const [],
  );

  group('U2-9 Layout Layar Outlet Harian', () {
    for (final size in _viewports) {
      for (final scale in _scales) {
        Future<void> pumpScreen(WidgetTester tester, Widget child) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);

          await tester.pumpWidget(
            ProviderScope(
              retry: (_, _) => null,
              overrides: [
                currentUserProvider.overrideWithValue(null),
                currentUserIdProvider.overrideWithValue('owner-1'),
                storeAccessProvider.overrideWith(_OwnerAccess.new),
                productsProvider.overrideWith(() => _Products(sampleProducts)),
                purchaseInvoicesProvider.overrideWith(
                  () => _Invoices(sampleInvoices),
                ),
                suppliersProvider.overrideWith(_Suppliers.new),
                stockOpnameSessionsProvider.overrideWith(
                  () => _Opnames(sampleOpnames),
                ),
                stockMovementsProvider.overrideWith((_) async => sampleMovements),
                attendanceRepositoryProvider.overrideWithValue(
                  _FakeAttendanceRepo(sampleEmployees),
                ),
                rekapKasRepositoryProvider.overrideWithValue(
                  _FakeRekapRepo(sampleSummary),
                ),
                cartProvider.overrideWith(_EmptyCart.new),
                cashRegisterStatusProvider.overrideWithValue(
                  const CashRegisterStatus(CashRegisterMode.closed),
                ),
              ],
              child: MaterialApp(
                theme: AppTheme.lightTheme,
                builder: (context, inner) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(scale)),
                  child: inner!,
                ),
                home: child,
              ),
            ),
          );
          await tester.pumpAndSettle();
        }

        testWidgets(
          'Produk ${size.width.toInt()}x${size.height.toInt()} skala $scale',
          (tester) async {
            await pumpScreen(tester, const ProductListScreen());
            expect(tester.takeException(), isNull);
            _expectTarget(tester, find.byKey(const Key('product-add-button')));
          },
        );

        testWidgets(
          'Pembelian ${size.width.toInt()}x${size.height.toInt()} skala $scale',
          (tester) async {
            await pumpScreen(tester, const PurchaseListScreen());
            expect(tester.takeException(), isNull);
            expect(find.byType(FloatingActionButton), findsNothing);
            _expectTarget(
              tester,
              find.byKey(const Key('purchase-create-button')),
            );
          },
        );

        testWidgets(
          'Opname ${size.width.toInt()}x${size.height.toInt()} skala $scale',
          (tester) async {
            await pumpScreen(tester, const StockOpnameListScreen());
            expect(tester.takeException(), isNull);
            expect(find.byType(FloatingActionButton), findsNothing);
            _expectTarget(
              tester,
              find.byKey(const Key('opname-create-button')),
            );
          },
        );

        testWidgets(
          'Mutasi ${size.width.toInt()}x${size.height.toInt()} skala $scale',
          (tester) async {
            await pumpScreen(tester, const StockMovementScreen());
            expect(tester.takeException(), isNull);
            expect(find.byType(FloatingActionButton), findsNothing);
            _expectTarget(
              tester,
              find.byKey(const Key('movement-adjust-button')),
            );
          },
        );

        testWidgets(
          'Absensi ${size.width.toInt()}x${size.height.toInt()} skala $scale',
          (tester) async {
            await pumpScreen(tester, const AttendanceScreen());
            expect(tester.takeException(), isNull);
            _expectTarget(tester, find.byTooltip('Rekap Absensi'));
            _expectTarget(tester, find.byTooltip('Kelola Karyawan'));
          },
        );

        testWidgets(
          'RekapKas ${size.width.toInt()}x${size.height.toInt()} skala $scale',
          (tester) async {
            await pumpScreen(tester, const RekapKasScreen());
            expect(tester.takeException(), isNull);
            _expectTarget(tester, find.byTooltip('Kelola Kategori'));
            _expectTarget(tester, find.byTooltip('Riwayat Harian'));
          },
        );
      }
    }
  });
}
