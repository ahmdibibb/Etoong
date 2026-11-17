import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/purchasing/models/goods_receipt.dart';
import 'package:etoong/features/purchasing/models/purchase_invoice.dart';
import 'package:etoong/features/purchasing/models/purchase_invoice_item.dart';
import 'package:etoong/features/purchasing/models/supplier.dart';
import 'package:etoong/features/purchasing/providers/purchasing_providers.dart';
import 'package:etoong/features/purchasing/screens/purchase_detail_screen.dart';
import 'package:etoong/features/purchasing/screens/purchase_form_screen.dart';
import 'package:etoong/features/purchasing/screens/purchase_list_screen.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';

class _AccessNotifier extends StoreAccessNotifier {
  _AccessNotifier(this.role, this.permissions);

  final String role;
  final Set<String> permissions;

  @override
  Future<StoreAccess> build() async =>
      StoreAccess(role: role, permissions: permissions);
}

class _Invoices extends PurchaseInvoicesNotifier {
  @override
  Future<List<PurchaseInvoice>> build() async => [_invoice()];
}

class _Suppliers extends SuppliersNotifier {
  @override
  Future<List<Supplier>> build() async => const [
    Supplier(id: 'sup-1', name: 'Pemasok Beras'),
  ];
}

PurchaseInvoiceItem _item({
  String id = 'item-1',
  int quantity = 10,
  int received = 4,
}) => PurchaseInvoiceItem(
  id: id,
  invoiceId: 'inv-1',
  productId: 'prod-1',
  quantity: quantity,
  unitCost: 5000,
  receivedQuantity: received,
  subtotal: quantity * 5000,
  productName: 'Beras Premium',
);

PurchaseInvoice _invoice({String status = 'partial'}) => PurchaseInvoice(
  id: 'inv-1',
  invoiceNumber: 'INV-2026-001',
  supplierId: 'sup-1',
  invoiceDate: DateTime(2026, 11, 1),
  status: status,
  subtotal: 50000,
  totalAmount: 50000,
  createdAt: DateTime(2026, 11, 1),
  supplier: const Supplier(id: 'sup-1', name: 'Pemasok Beras'),
  items: [_item()],
);

GoodsReceipt _receipt() => GoodsReceipt(
  id: 'gr-1',
  receiptNumber: 'GR-001',
  invoiceId: 'inv-1',
  status: 'posted',
  receivedAt: DateTime(2026, 11, 2),
  items: const [
    GoodsReceiptItem(
      id: 'gri-1',
      receiptId: 'gr-1',
      invoiceItemId: 'item-1',
      productId: 'prod-1',
      quantityReceived: 4,
      unitCost: 5000,
      productName: 'Beras Premium',
    ),
  ],
);

Future<void> _pump(
  WidgetTester tester,
  Widget screen, {
  required String role,
  required Set<String> permissions,
  String invoiceStatus = 'partial',
  Size size = const Size(1280, 800),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        storeAccessProvider.overrideWith(
          () => _AccessNotifier(role, permissions),
        ),
        purchaseInvoicesProvider.overrideWith(_Invoices.new),
        suppliersProvider.overrideWith(_Suppliers.new),
        purchaseInvoiceDetailProvider(
          'inv-1',
        ).overrideWith((ref) async => _invoice(status: invoiceStatus)),
        goodsReceiptsProvider(
          'inv-1',
        ).overrideWith((ref) async => [_receipt()]),
      ],
      child: MaterialApp(
        theme: ThemeData(
          fontFamily: 'Inter',
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0F172A)),
        ),
        home: MediaQuery(
          data: MediaQueryData(size: size),
          child: screen,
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

  group('Pembelian: aksi mengikuti izin', () {
    testWidgets('purchasing.manage melihat Faktur Baru dan kelola pemasok', (
      tester,
    ) async {
      await _pump(
        tester,
        const PurchaseListScreen(),
        role: StoreRole.manager,
        permissions: {Perm.purchasingManage, Perm.purchasingReceive},
      );

      expect(find.text('Faktur Baru'), findsOneWidget);

      await tester.tap(find.byTooltip('Pemasok'));
      await tester.pumpAndSettle();
      expect(find.text('Tambah'), findsOneWidget);
      expect(find.byTooltip('Ubah pemasok'), findsOneWidget);
    });

    testWidgets(
      'penerima saja tidak ditawari Faktur Baru maupun ubah pemasok',
      (tester) async {
        await _pump(
          tester,
          const PurchaseListScreen(),
          role: StoreRole.warehouse,
          permissions: {Perm.purchasingReceive, Perm.inventoryView},
        );

        expect(find.text('Pembelian'), findsOneWidget);
        expect(find.text('Faktur Baru'), findsNothing);

        await tester.tap(find.byTooltip('Pemasok'));
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byType(BottomSheet),
            matching: find.text('Pemasok Beras'),
          ),
          findsOneWidget,
        );
        expect(find.text('Tambah'), findsNothing);
        expect(find.byTooltip('Ubah pemasok'), findsNothing);
      },
    );

    testWidgets('detail: penerima saja hanya melihat Terima Barang', (
      tester,
    ) async {
      await _pump(
        tester,
        const PurchaseDetailScreen(invoiceId: 'inv-1'),
        role: StoreRole.warehouse,
        permissions: {Perm.purchasingReceive},
      );

      expect(find.text('Terima Barang'), findsOneWidget);
      expect(find.byTooltip('Batalkan faktur'), findsNothing);
      expect(find.text('Ubah'), findsNothing);
      expect(find.byTooltip('Batalkan penerimaan'), findsNothing);
    });

    testWidgets('detail: purchasing.manage melihat batal, ubah, dan reversal', (
      tester,
    ) async {
      await _pump(
        tester,
        const PurchaseDetailScreen(invoiceId: 'inv-1'),
        role: StoreRole.manager,
        permissions: {Perm.purchasingManage},
        invoiceStatus: 'draft',
      );

      expect(find.byTooltip('Batalkan faktur'), findsOneWidget);
      expect(find.text('Ubah'), findsOneWidget);
      expect(find.byTooltip('Batalkan penerimaan'), findsOneWidget);
      // Tanpa purchasing.receive, penerimaan tidak ditawarkan.
      expect(find.text('Terima Barang'), findsNothing);
    });

    testWidgets('formulir faktur: tambah pemasok hanya untuk pengelola', (
      tester,
    ) async {
      await _pump(
        tester,
        const PurchaseFormScreen(),
        role: StoreRole.manager,
        permissions: {Perm.purchasingManage},
      );

      expect(find.byTooltip('Tambah pemasok'), findsOneWidget);
    });

    testWidgets(
      'formulir faktur: penerima saja tidak ditawari tambah pemasok',
      (tester) async {
        await _pump(
          tester,
          const PurchaseFormScreen(),
          role: StoreRole.warehouse,
          permissions: {Perm.purchasingReceive},
        );

        expect(find.text('Faktur Pembelian Baru'), findsOneWidget);
        expect(find.byTooltip('Tambah pemasok'), findsNothing);
      },
    );
  });
}
