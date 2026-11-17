import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/cash_shift/models/cash_shift.dart';
import 'package:etoong/features/cash_shift/providers/cash_shift_providers.dart';
import 'package:etoong/features/cash_shift/screens/cash_shift_screen.dart';
import 'package:etoong/features/inventory/screens/stock_movement_screen.dart';
import 'package:etoong/features/purchasing/models/purchase_invoice.dart';
import 'package:etoong/features/purchasing/providers/purchasing_providers.dart';
import 'package:etoong/features/purchasing/screens/purchase_list_screen.dart';
import 'package:etoong/features/rbac/screens/manage_access_screen.dart';
import 'package:etoong/models/product.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/models/stock_movement.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/inventory_provider.dart';
import 'package:etoong/providers/product_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

/// Ukuran layar yang wajib aman: ponsel kecil, ponsel umum, ponsel besar,
/// tablet portrait, tablet landscape, dan tablet besar.
const List<Size> _viewports = [
  Size(360, 640),
  Size(390, 844),
  Size(414, 896),
  Size(800, 1280),
  Size(1024, 768),
  Size(1280, 800),
];

class _FakeAccess extends StoreAccessNotifier {
  @override
  Future<StoreAccess> build() async => const StoreAccess(
    role: StoreRole.owner,
    permissions: {
      Perm.posSell,
      Perm.inventoryView,
      Perm.inventoryAdjust,
      Perm.purchasingManage,
      Perm.purchasingReceive,
      Perm.shiftOpen,
      Perm.shiftClose,
      Perm.shiftCashMovement,
      Perm.staffManage,
      Perm.opnameCount,
      Perm.opnameReview,
      Perm.opnameApprove,
      Perm.opnamePost,
    },
  );
}

class _FakeActiveShift extends ActiveShiftNotifier {
  @override
  Future<CashShift?> build() async => CashShift(
    id: 'sh1',
    storeId: 'st1',
    shiftNumber: 'SHIFT-20261102-01',
    status: 'open',
    openingCash: 100000,
    cashSales: 150000,
    nonCashSales: 90000,
    cashInTotal: 20000,
    cashOutTotal: 30000,
    transactionCount: 12,
    openedAt: DateTime(2026, 11, 2, 8),
  );
}

class _FakeShiftHistory extends ShiftHistoryNotifier {
  @override
  Future<List<CashShift>> build() async => [
    CashShift(
      id: 'sh0',
      storeId: 'st1',
      shiftNumber: 'SHIFT-20261101-01',
      status: 'closed',
      openingCash: 50000,
      closingCash: 200000,
      cashDifference: -5000,
      openedAt: DateTime(2026, 11, 1, 8),
      closedAt: DateTime(2026, 11, 1, 20),
    ),
  ];
}

class _FakeMembers extends StoreMembersNotifier {
  @override
  Future<List<StoreMember>> build() async => [
    StoreMember(
      storeId: 'st1',
      userId: 'u1',
      role: StoreRole.owner,
      createdAt: DateTime(2026, 1, 1),
      fullName: 'Pemilik Toko',
      email: 'owner@example.com',
    ),
    StoreMember(
      storeId: 'st1',
      userId: 'u2',
      role: StoreRole.cashier,
      createdAt: DateTime(2026, 1, 2),
      fullName: 'Kasir Satu',
      email: 'kasir@example.com',
    ),
  ];
}

final List<StockMovement> _fakeMovements = [
  StockMovement(
    id: 'm1',
    storeId: 'st1',
    productId: 'p1',
    movementType: 'sale',
    quantityDelta: -2,
    balanceAfter: 8,
    occurredAt: DateTime(2026, 11, 2, 10),
    productName: 'Kopi Susu',
  ),
  StockMovement(
    id: 'm2',
    storeId: 'st1',
    productId: 'p1',
    movementType: 'purchase_receipt',
    quantityDelta: 10,
    balanceAfter: 10,
    occurredAt: DateTime(2026, 11, 1, 9),
    productName: 'Kopi Susu',
  ),
];

class _FakeProducts extends ProductsNotifier {
  @override
  Future<List<Product>> build() async => [
    Product(
      id: 'p1',
      name: 'Kopi Susu',
      category: 'Minuman',
      price: 15000,
      currentStock: 8,
      trackStock: true,
      minStock: 3,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    ),
  ];
}

class _FakeInvoices extends PurchaseInvoicesNotifier {
  @override
  Future<List<PurchaseInvoice>> build() async => [
    PurchaseInvoice(
      id: 'inv1',
      invoiceNumber: 'INV-2026-001',
      supplierId: 's1',
      invoiceDate: DateTime(2026, 11, 1),
      status: 'partial',
      totalAmount: 500000,
      createdAt: DateTime(2026, 11, 1),
    ),
  ];
}

Future<void> _pumpAt(WidgetTester tester, Size size, Widget screen) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        // Layar yang membaca identitas pengguna tidak boleh menyentuh
        // Supabase.instance di test widget.
        currentUserProvider.overrideWithValue(null),
        currentUserIdProvider.overrideWithValue(null),
        storeAccessProvider.overrideWith(_FakeAccess.new),
        activeShiftProvider.overrideWith(_FakeActiveShift.new),
        shiftHistoryProvider.overrideWith(_FakeShiftHistory.new),
        storeMembersProvider.overrideWith(_FakeMembers.new),
        productsProvider.overrideWith(_FakeProducts.new),
        stockMovementsProvider.overrideWith((ref) async => _fakeMovements),
        purchaseInvoicesProvider.overrideWith(_FakeInvoices.new),
      ],
      child: MaterialApp(home: screen),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID', null);
  });

  final screens = <String, Widget>{
    'Shift Kasir': const CashShiftScreen(),
    'Kelola Akses': const ManageAccessScreen(),
    'Mutasi Stok': const StockMovementScreen(),
    'Pembelian': const PurchaseListScreen(),
  };

  for (final entry in screens.entries) {
    for (final size in _viewports) {
      testWidgets(
        '${entry.key} tidak overflow pada ${size.width.toInt()}x${size.height.toInt()}',
        (tester) async {
          await _pumpAt(tester, size, entry.value);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
