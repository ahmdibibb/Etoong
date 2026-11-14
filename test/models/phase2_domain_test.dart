import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/cash_shift/models/cash_shift.dart';
import 'package:etoong/features/purchasing/models/purchase_invoice.dart';
import 'package:etoong/features/purchasing/models/purchase_invoice_item.dart';
import 'package:etoong/models/product.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/models/stock_opname_item.dart';
import 'package:etoong/utils/idempotency.dart';
import 'package:flutter_test/flutter_test.dart';

Product _product({
  String id = 'p1',
  int price = 5000,
  int currentStock = 10,
  bool trackStock = true,
  bool isService = false,
  int minStock = 0,
}) {
  return Product(
    id: id,
    name: 'Produk',
    category: 'Makanan',
    price: price,
    currentStock: currentStock,
    trackStock: trackStock,
    isService: isService,
    minStock: minStock,
    unit: 'pcs',
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  );
}

PurchaseInvoiceItem _invoiceItem({
  int quantity = 10,
  int received = 0,
  int unitCost = 1000,
}) {
  return PurchaseInvoiceItem(
    id: 'i1',
    invoiceId: 'inv1',
    productId: 'p1',
    quantity: quantity,
    unitCost: unitCost,
    receivedQuantity: received,
    subtotal: quantity * unitCost,
  );
}

void main() {
  group('Product metadata Phase 2', () {
    test('toJson tidak pernah mengirim current_stock', () {
      final json = _product().toJson();
      expect(json.containsKey('current_stock'), isFalse);
      expect(json['unit'], 'pcs');
      expect(json['is_active'], isTrue);
    });

    test('fromJson membaca kolom baru dengan default aman', () {
      final product = Product.fromJson({
        'id': 'p1',
        'name': 'Kopi',
        'category': 'Minuman',
        'price': 15000,
        'current_stock': 4,
        'track_stock': true,
        'created_at': '2026-01-01T00:00:00Z',
        'updated_at': '2026-01-01T00:00:00Z',
      });
      expect(product.unit, 'pcs');
      expect(product.minStock, 0);
      expect(product.isActive, isTrue);
      expect(product.purchasePrice, isNull);
      expect(product.tracksInventory, isTrue);
    });

    test('produk jasa tidak melacak stok dan tidak pernah stok menipis', () {
      final service = _product(isService: true, trackStock: true, minStock: 5);
      expect(service.tracksInventory, isFalse);
      expect(service.isLowStock, isFalse);
    });

    test('stok menipis dihitung dari min_stock', () {
      expect(_product(currentStock: 3, minStock: 3).isLowStock, isTrue);
      expect(_product(currentStock: 4, minStock: 3).isLowStock, isFalse);
    });

    test('produk nonaktif tidak ditampilkan sebagai stok menipis', () {
      final inactive = Product(
        id: 'inactive',
        name: 'Produk Nonaktif',
        category: 'Makanan',
        price: 5000,
        currentStock: 0,
        trackStock: true,
        minStock: 5,
        isActive: false,
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      );

      expect(inactive.isLowStock, isFalse);
    });
  });

  group('Varians stok opname memakai delta, bukan nilai absolut', () {
    test('stok sistem 8, fisik 7 menghasilkan variance -1', () {
      final item = StockOpnameItem(
        id: 'i1',
        sessionId: 's1',
        productId: 'p1',
        productName: 'Kopi',
        systemStock: 10,
        expectedAtCount: 8,
        physicalCount: 7,
        variance: -1,
        countVersion: 1,
        createdAt: DateTime(2026, 1, 1),
      );
      expect(item.expected, 8);
      expect(item.signedVariance, -1);
      expect(item.hasDiscrepancy, isTrue);
      expect(item.discrepancyLabel, '-1');

      // Setelah hitung terjadi penjualan 1 (stok 6), posting memakai delta
      // -1 sehingga stok akhir 5 — bukan ditimpa menjadi 7 atau 8.
      const stockAfterSales = 6;
      expect(stockAfterSales + item.signedVariance, 5);
    });

    test('tanpa expected_at_count memakai snapshot system_stock', () {
      final item = StockOpnameItem(
        id: 'i2',
        sessionId: 's1',
        productId: 'p1',
        productName: 'Teh',
        systemStock: 5,
        physicalCount: 6,
        createdAt: DateTime(2026, 1, 1),
      );
      expect(item.expected, 5);
      expect(item.signedVariance, 1);
      expect(item.discrepancyType, 'surplus');
    });
  });

  group('Penerimaan barang parsial', () {
    test('outstanding berkurang sesuai penerimaan', () {
      final item = _invoiceItem(quantity: 10, received: 4);
      expect(item.outstanding, 6);
      expect(item.isFullyReceived, isFalse);
      expect(_invoiceItem(quantity: 10, received: 10).isFullyReceived, isTrue);
    });

    test('progres faktur dan kemampuan terima mengikuti sisa', () {
      final invoice = PurchaseInvoice(
        id: 'inv1',
        invoiceNumber: 'INV-1',
        supplierId: 's1',
        invoiceDate: DateTime(2026, 1, 1),
        status: 'partial',
        createdAt: DateTime(2026, 1, 1),
        items: [_invoiceItem(quantity: 10, received: 4)],
      );
      expect(invoice.orderedUnitCount, 10);
      expect(invoice.receivedUnitCount, 4);
      expect(invoice.receivedProgress, closeTo(0.4, 1e-9));
      expect(invoice.canReceive, isTrue);
    });
  });

  group('Rekonsiliasi kas shift', () {
    CashShift shift({
      int opening = 100000,
      int cashSales = 150000,
      int nonCash = 90000,
      int cashIn = 20000,
      int cashOut = 30000,
      int? closing,
      int? expected,
      int priorVoid = 0,
    }) {
      return CashShift(
        id: 'sh1',
        storeId: 'st1',
        shiftNumber: 'SHIFT-1',
        status: closing == null ? 'open' : 'closed',
        openingCash: opening,
        expectedCash: expected,
        cashSales: cashSales,
        nonCashSales: nonCash,
        priorShiftVoidCash: priorVoid,
        cashInTotal: cashIn,
        cashOutTotal: cashOut,
        closingCash: closing,
        openedAt: DateTime(2026, 1, 1, 8),
      );
    }

    test('uang diharapkan = modal + tunai + kas masuk - kas keluar', () {
      expect(shift().computedExpectedCash, 240000);
    });

    test('expected_cash server menang atas rumus lokal', () {
      expect(shift(expected: 275000).computedExpectedCash, 275000);
    });

    test('pembatalan dari shift lain mengurangi rumus cadangan', () {
      expect(shift(priorVoid: 40000).computedExpectedCash, 200000);
    });

    test('penjualan non-tunai tidak masuk laci', () {
      final a = shift(nonCash: 0).computedExpectedCash;
      final b = shift(nonCash: 500000).computedExpectedCash;
      expect(a, b);
    });

    test('selisih dihitung dari uang fisik', () {
      expect(shift(closing: 235000).computedDifference, -5000);
      expect(shift(closing: 240000).computedDifference, 0);
      expect(shift(closing: 250000).computedDifference, 10000);
    });
  });

  group('Koreksi setelah tutup (post_close_corrections)', () {
    CashShift parse(Object? corrections) => CashShift.fromJson({
      'id': 'sh1',
      'store_id': 'st1',
      'shift_number': 'SHIFT-1',
      'status': 'closed',
      'opening_cash': 100000,
      'opened_at': '2026-11-12T01:00:00Z',
      'post_close_corrections': corrections,
    });

    test('map dengan item diparse lengkap', () {
      final shift = parse({
        'count': 2,
        'cash_effect': -30000,
        'items': [
          {
            'type': 'sale_void',
            'reference': 'TRX-1',
            'occurred_at': '2026-11-12T14:00:00Z',
            'amount': 20000,
            'cash_impact': -20000,
            'reason': 'Salah input',
          },
          {
            'type': 'cash_movement',
            'occurred_at': '2026-11-12T15:00:00Z',
            'amount': 10000,
            'cash_impact': -10000,
          },
        ],
      });

      final corrections = shift.postCloseCorrections!;
      expect(corrections.count, 2);
      expect(corrections.cashEffect, -30000);
      expect(corrections.isEmpty, isFalse);
      expect(corrections.items, hasLength(2));
      expect(corrections.items.first.typeLabel, 'Pembatalan penjualan');
      expect(corrections.items.first.reference, 'TRX-1');
      expect(corrections.items.first.reason, 'Salah input');
      expect(corrections.items.last.typeLabel, 'Kas keluar');
    });

    test('null untuk shift terbuka', () {
      expect(parse(null).postCloseCorrections, isNull);
    });

    test('kunci yang tidak ada tetap aman', () {
      expect(parse('bukan-map').postCloseCorrections, isNull);
    });

    test('prior_shift_void_cash dibaca dari JSON', () {
      final shift = CashShift.fromJson({
        'id': 'sh1',
        'store_id': 'st1',
        'shift_number': 'SHIFT-1',
        'status': 'open',
        'opening_cash': 100000,
        'prior_shift_void_cash': 25000,
        'opened_at': '2026-11-12T01:00:00Z',
      });
      expect(shift.priorShiftVoidCash, 25000);
    });
  });

  group('StoreAccess', () {
    test('can hanya untuk izin yang dimiliki', () {
      const access = StoreAccess(
        role: StoreRole.cashier,
        permissions: {Perm.posSell, Perm.inventoryView},
      );
      expect(access.can(Perm.posSell), isTrue);
      expect(access.can(Perm.purchasingManage), isFalse);
      expect(StoreAccess.empty.can(Perm.posSell), isFalse);
    });
  });

  group('Idempotency', () {
    test('kunci berprefix dan unik antar percobaan', () {
      final keys = List.generate(50, (_) => Idempotency.newKey('receipt'));
      expect(keys.every((k) => k.startsWith('receipt:')), isTrue);
      expect(keys.toSet().length, keys.length);
    });
  });
}
