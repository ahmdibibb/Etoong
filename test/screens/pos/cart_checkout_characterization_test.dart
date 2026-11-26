import 'dart:async';

import 'package:etoong/config/permissions.dart';
import 'package:etoong/providers/rbac_provider.dart';

import 'package:etoong/features/cash_shift/models/cash_shift.dart';
import 'package:etoong/features/cash_shift/providers/cash_shift_providers.dart';
import 'package:etoong/models/cart_item.dart';
import 'package:etoong/models/register.dart';
import 'package:etoong/models/transaction.dart';
import 'package:etoong/models/transaction_item.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/cart_provider.dart';
import 'package:etoong/providers/register_provider.dart';
import 'package:etoong/providers/saved_order_provider.dart';
import 'package:etoong/providers/transaction_provider.dart';
import 'package:etoong/screens/pos/cart_screen.dart';
import 'package:etoong/services/receipt/receipt_preview.dart';
import 'package:etoong/services/receipt/receipt_widgets.dart';
import 'package:etoong/services/transaction_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'cart_screen_fixture.dart';

final _date = DateTime.utc(2026, 1, 15);

const _user = User(
  id: 'kasir-1',
  appMetadata: {},
  userMetadata: {},
  aud: 'authenticated',
  createdAt: '2026-01-15T00:00:00Z',
);

const _register = Register(
  id: 'register-1',
  storeId: 'toko-1',
  code: 'R1',
  name: 'Kasir depan',
  isActive: true,
);

class _SelectedRegister extends SelectedRegisterNotifier {
  _SelectedRegister(this.register);

  final Register? register;

  @override
  Future<Register?> build() async => register;
}

class _ActiveShift extends ActiveShiftNotifier {
  _ActiveShift(this.openedBy);

  final String openedBy;

  @override
  Future<CashShift?> build() async => CashShift(
    id: 'shift-1',
    storeId: 'toko-1',
    registerId: 'register-1',
    shiftNumber: 'S1',
    status: 'open',
    openingCash: 0,
    openedBy: openedBy,
    openedAt: _date,
  );
}

final _serverSale = Transaction(
  id: 'sale-server',
  invoiceNumber: 'INV-SERVER',
  totalAmount: 68200,
  subtotalAmount: 62000,
  taxAmount: 6200,
  paymentMethod: 'Cash',
  createdAt: _date,
  items: [
    for (final (id, name, price, quantity, subtotal) in [
      ('kopi', 'Kopi Harga Server', 21000, 2, 42000),
      ('roti', 'Roti Bakar', 15000, 1, 15000),
      ('teh', 'Teh Melati', 5000, 1, 5000),
    ])
      TransactionItem(
        id: 'line-$id',
        transactionId: 'sale-server',
        productId: id,
        productName: name,
        productPrice: price,
        quantity: quantity,
        subtotal: subtotal,
      ),
  ],
);

typedef _SaleCall = ({
  String? orderId,
  String registerId,
  String invoiceNumber,
  int total,
  int discount,
  String method,
  String cashierId,
  List<Map<String, dynamic>> items,
  String? key,
});

class _Sales extends TransactionService {
  final calls = <_SaleCall>[];
  Future<Transaction> Function() reply = () async => _serverSale;

  @override
  Future<Transaction> createTransaction({
    required String registerId,
    required String invoiceNumber,
    required int totalAmount,
    required String paymentMethod,
    required String cashierId,
    required List<Map<String, dynamic>> items,
    int discountAmount = 0,
    bool isTaxExempt = false,
    String? taxExemptReason,
    String? idempotencyKey,
  }) {
    calls.add((
      orderId: null,
      registerId: registerId,
      invoiceNumber: invoiceNumber,
      total: totalAmount,
      discount: discountAmount,
      method: paymentMethod,
      cashierId: cashierId,
      items: items,
      key: idempotencyKey,
    ));
    return reply();
  }

  @override
  Future<Transaction> checkoutSavedOrder({
    required String registerId,
    required String orderId,
    required String invoiceNumber,
    required int totalAmount,
    required String paymentMethod,
    required String cashierId,
    required List<Map<String, dynamic>> items,
    required String idempotencyKey,
    int discountAmount = 0,
    bool isTaxExempt = false,
    String? taxExemptReason,
  }) {
    calls.add((
      orderId: orderId,
      registerId: registerId,
      invoiceNumber: invoiceNumber,
      total: totalAmount,
      discount: discountAmount,
      method: paymentMethod,
      cashierId: cashierId,
      items: items,
      key: idempotencyKey,
    ));
    return reply();
  }
}

SavedOrder _order({String? serverId}) => SavedOrder(
  id: 'order-lokal',
  serverId: serverId,
  tableName: 'Meja 1',
  items: cartFixtureItems,
  createdAt: _date,
);

class _SavedOrders extends SavedOrderNotifier {
  _SavedOrders([this.initial]);

  final SavedOrder? initial;
  final conversions = <(String, String, bool)>[];
  final writes = <(String, String, List<CartItem>)>[];
  final pendingWrites = <Completer<SavedOrderSaveResult>>[];

  @override
  List<SavedOrder> build() => [?initial];

  @override
  Future<void> convertToSale(
    String orderId,
    String transactionId, {
    bool serverAlreadyConverted = false,
  }) async {
    conversions.add((orderId, transactionId, serverAlreadyConverted));
  }

  @override
  Future<SavedOrderSaveResult> saveOrder(
    String tableName,
    List<CartItem> items, {
    String? orderId,
    int? expectedVersion,
  }) {
    writes.add(('save', tableName, items));
    return _pendingWrite();
  }

  @override
  Future<SavedOrderSaveResult> updateOrder(
    String orderId,
    List<CartItem> items,
  ) {
    writes.add(('update', orderId, items));
    return _pendingWrite();
  }

  Future<SavedOrderSaveResult> _pendingWrite() {
    final pending = Completer<SavedOrderSaveResult>();
    pendingWrites.add(pending);
    return pending.future;
  }
}

Future<ProviderContainer> _pumpCart(
  WidgetTester tester,
  _Sales sales, {
  _SavedOrders? saved,
  Register? register = _register,
  String openedBy = 'kasir-1',
  bool canDiscount = false,
  bool hasRegisters = true,
  bool canManageRegisters = false,
}) async {
  tester.view.physicalSize = const Size(1000, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final container = await cartFixtureContainer(
    user: _user,
    paperSize: '80mm',
    canDiscount: canDiscount,
    overrides: [
      selectedRegisterProvider.overrideWith(() => _SelectedRegister(register)),
      authorizedRegistersProvider.overrideWith(
        (_) async => [if (hasRegisters) _register],
      ),
      canProvider(Perm.shiftManage).overrideWithValue(canManageRegisters),
      canProvider(Perm.storeSettings).overrideWithValue(canManageRegisters),
      activeShiftProvider.overrideWith(() => _ActiveShift(openedBy)),
      profileProvider.overrideWith((_) async => null),
      transactionServiceProvider.overrideWithValue(sales),
      savedOrdersProvider.overrideWith(() => saved ?? _SavedOrders()),
    ],
  );
  await container.read(selectedRegisterProvider.future);
  await container.read(authorizedRegistersProvider.future);
  await container.read(activeShiftProvider.future);
  await container.read(profileProvider.future);
  if (saved?.initial case final order?) {
    container.read(activeSavedOrderIdProvider.notifier).set(order.id);
    container.read(activeSavedOrderNameProvider.notifier).set(order.tableName);
  }
  final navigator = GlobalKey<NavigatorState>();
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        navigatorKey: navigator,
        home: const Scaffold(body: Text('POS uji')),
      ),
    ),
  );
  unawaited(
    navigator.currentState!.push<void>(
      MaterialPageRoute(builder: (_) => const CartScreen()),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

Finder get _pay => find.text('Bayar Rp 66.000');
Finder get _receipt => find.byType(ReceiptPreviewDialog);

Finder _field(String hint) => find.byWidgetPredicate(
  (widget) => widget is TextField && widget.decoration?.hintText == hint,
);

Future<void> _enterCash(WidgetTester tester, String amount) async {
  await tester.enterText(_field('Uang diterima'), amount);
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
}

Future<void> _waitForErrorSnackBarToClose(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 4));
  await tester.pumpAndSettle();
}

Future<void> _save(WidgetTester tester, {required bool active}) async {
  await tester.tap(find.byTooltip('Simpan Pesanan (Hold)'));
  await tester.pumpAndSettle();
  if (!active) {
    await tester.tap(find.text('Meja 1'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byWidgetPredicate((widget) => widget is ElevatedButton),
        matching: find.text('Simpan Pesanan'),
      ),
    );
    await tester.pumpAndSettle();
  }
}

void main() {
  testWidgets('Bayar tidak menulis transaksi untuk laci orang lain', (
    tester,
  ) async {
    final sales = _Sales();
    await _pumpCart(tester, sales, openedBy: 'kasir-lain');
    await _enterCash(tester, '80000');
    await tester.tap(_pay);
    await tester.pumpAndSettle();
    expect(sales.calls, isEmpty);
    expect(
      find.textContaining('Laci masih dibuka oleh kasir lain'),
      findsOneWidget,
    );
  });

  testWidgets('C0.1 bayar tunai mengirim item dan membuka struk server', (
    tester,
  ) async {
    final sales = _Sales();
    final container = await _pumpCart(tester, sales);
    await _enterCash(tester, '80000');

    await tester.tap(_pay);
    await tester.pumpAndSettle();

    final call = sales.calls.single;
    expect(call.orderId, isNull);
    expect(call.registerId, 'register-1');
    expect(call.cashierId, 'kasir-1');
    expect(call.method, 'Cash');
    expect(call.total, 66000);
    expect(call.items, [
      {
        'product_id': 'kopi',
        'product_name': 'Kopi Susu',
        'product_price': 20000,
        'quantity': 2,
        'subtotal': 40000,
        'discount_amount': 0,
      },
      {
        'product_id': 'roti',
        'product_name': 'Roti Bakar',
        'product_price': 15000,
        'quantity': 1,
        'subtotal': 15000,
        'discount_amount': 0,
      },
      {
        'product_id': 'teh',
        'product_name': 'Teh Melati',
        'product_price': 5000,
        'quantity': 1,
        'subtotal': 5000,
        'discount_amount': 0,
      },
    ]);
    expect(container.read(cartProvider), isEmpty);
    final receipt = tester.widget<ReceiptPreviewDialog>(_receipt);
    expect(receipt.transaction, same(_serverSale));
    expect(receipt.method, 'Tunai');
    expect(receipt.receivedAmount, 80000);
    expect(find.text('Rp 68.200'), findsOneWidget);
    expect(find.text('Rp 62.000'), findsOneWidget);
    expect(find.text('Rp 6.200'), findsOneWidget);
    expect(find.text('2x Kopi Harga Server'), findsOneWidget);
    expect(find.text('Kembali'), findsOneWidget);
    expect(find.text('Rp 11.800'), findsOneWidget);
    expect(find.text('Rp 14.000'), findsNothing);
  });

  testWidgets(
    'C0.1 struk menampilkan kekurangan jika total server lebih tinggi',
    (tester) async {
      await _pumpCart(tester, _Sales());
      await _enterCash(tester, '66000');

      await tester.tap(_pay);
      await tester.pumpAndSettle();

      expect(_receipt, findsOneWidget);
      expect(find.text('Kekurangan'), findsOneWidget);
      expect(find.text('Rp 2.200'), findsOneWidget);
      expect(find.text('Kurang Bayar'), findsOneWidget);
      expect(find.text('Kembali'), findsNothing);
      expect(find.textContaining('LUNAS'), findsNothing);
    },
  );

  for (final cash in ['80000', '55000']) {
    testWidgets('C0 diskon sebelum pajak saat uang diterima $cash', (
      tester,
    ) async {
      final sales = _Sales();
      await _pumpCart(tester, sales, canDiscount: true);
      await tester.enterText(_field('Diskon nominal (opsional)'), '10000');
      await _enterCash(tester, cash);
      final pay = find.textContaining('Bayar Rp ');
      final payLabel = tester.widget<Text>(pay).data;

      await tester.tap(pay);
      await tester.pumpAndSettle();

      expect(sales.calls, hasLength(1));
      final call = sales.calls.single;
      expect(call.orderId, isNull);
      expect(call.discount, 10000);
      expect(call.total, 55000); // (60.000 - 10.000) + 10% dari 50.000.
      expect(payLabel, 'Bayar Rp 55.000');
    });
  }

  testWidgets('struk tagihan menampilkan pajak setelah diskon', (tester) async {
    await _pumpCart(tester, _Sales(), canDiscount: true);
    await tester.enterText(_field('Diskon nominal (opsional)'), '10000');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Cetak Tagihan / Tiket Dapur'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Struk Tagihan (Bill)'));
    await tester.pumpAndSettle();

    Finder onBill(Finder finder) =>
        find.descendant(of: _receipt, matching: finder);
    final taxRow = onBill(
      find.byWidgetPredicate(
        (widget) =>
            widget is MockupReceiptRow && widget.label.endsWith('(10%)'),
      ),
    );
    expect(onBill(find.text('TOTAL TAGIHAN')), findsOneWidget);
    expect(onBill(find.text('Rp 60.000')), findsOneWidget);
    expect(onBill(find.text('- Rp 10.000')), findsOneWidget);
    expect(
      find.descendant(of: taxRow, matching: find.text('Rp 5.000')),
      findsOneWidget,
      reason:
          'Baris pajak berisi ${tester.widget<MockupReceiptRow>(taxRow).value}',
    );
    expect(onBill(find.text('Rp 55.000')), findsOneWidget);
  });

  testWidgets('C0.2 pembayaran ditolak jika belum memilih laci', (
    tester,
  ) async {
    final sales = _Sales();
    final container = await _pumpCart(tester, sales, register: null);
    await _enterCash(tester, '80000');

    await tester.tap(_pay);
    await tester.pumpAndSettle();

    expect(
      find.text('Pilih laci untuk perangkat ini di Pengaturan > Perangkat.'),
      findsOneWidget,
    );
    expect(sales.calls, isEmpty);
    expect(container.read(cartProvider), cartFixtureItems);
  });

  for (final manage in [true, false]) {
    testWidgets('nol laci aktif menahan pembayaran, pengelola=$manage', (
      tester,
    ) async {
      final sales = _Sales();
      await _pumpCart(
        tester,
        sales,
        register: null,
        hasRegisters: false,
        canManageRegisters: manage,
      );
      await _enterCash(tester, '80000');
      await tester.tap(_pay);
      await tester.pumpAndSettle();
      expect(
        find.text(
          manage
              ? 'Belum ada laci aktif di cabang ini.'
              : 'Belum ada laci aktif. Hubungi Pemilik atau Manajer.',
        ),
        findsOneWidget,
      );
      expect(find.text('Kelola laci'), manage ? findsOneWidget : findsNothing);
      expect(find.text('Buka Kasir'), findsNothing);
      expect(sales.calls, isEmpty);
    });
  }

  for (final rebuild in [true, false]) {
    testWidgets('C0.3 dua tap ${rebuild ? 'sesudah' : 'sebelum'} rebuild', (
      tester,
    ) async {
      final pending = Completer<Transaction>();
      final sales = _Sales()..reply = () => pending.future;
      final container = await _pumpCart(tester, sales);
      await _enterCash(tester, '80000');
      final center = tester.getCenter(_pay);

      await tester.tapAt(center);
      expect(sales.calls, hasLength(1));
      if (rebuild) {
        await tester.pump();
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
      }
      await tester.tapAt(center);

      expect(sales.calls, hasLength(1));
      expect(sales.calls.single.key, isNotEmpty);
      pending.completeError(Exception('checkout gagal'));
      await tester.pumpAndSettle();
      expect(container.read(cartProvider), cartFixtureItems);
    });
  }

  testWidgets('C0.4 coba lagi memakai key dan nomor invoice yang sama', (
    tester,
  ) async {
    final sales = _Sales()..reply = () async => throw Exception('gagal');
    final container = await _pumpCart(tester, sales);
    await _enterCash(tester, '80000');

    await tester.tap(_pay);
    await tester.pumpAndSettle();
    expect(find.text('Terjadi kesalahan. Coba lagi.'), findsOneWidget);
    expect(_receipt, findsNothing);
    expect(container.read(cartProvider), cartFixtureItems);
    final first = sales.calls.single;
    expect(first.key, isNotEmpty);
    await _waitForErrorSnackBarToClose(tester);

    sales.reply = () async => _serverSale;
    await tester.tap(_pay);
    await tester.pumpAndSettle();

    expect(sales.calls, hasLength(2));
    expect(sales.calls.last.key, first.key);
    expect(sales.calls.last.invoiceNumber, first.invoiceNumber);
    expect(_receipt, findsOneWidget);
    expect(container.read(cartProvider), isEmpty);
  });

  for (final serverId in ['order-server', null]) {
    testWidgets('C0.5 bayar pesanan aktif (${serverId ?? 'lokal'})', (
      tester,
    ) async {
      final sales = _Sales();
      final saved = _SavedOrders(_order(serverId: serverId));
      final container = await _pumpCart(tester, sales, saved: saved);
      await _enterCash(tester, '80000');

      await tester.tap(_pay);
      await tester.pumpAndSettle();

      // KARAKTERISASI: order tanpa ID server memakai createTransaction.
      expect(sales.calls.single.orderId, serverId);
      expect(saved.conversions, [
        ('order-lokal', 'sale-server', serverId != null),
      ]);
      expect(container.read(activeSavedOrderIdProvider), isNull);
      expect(container.read(activeSavedOrderNameProvider), isNull);
      expect(container.read(cartProvider), isEmpty);
      expect(tester.widget<ReceiptPreviewDialog>(_receipt).orderName, 'Meja 1');
    });
  }

  testWidgets('C0.6 uang tunai Rp 65.999 ditolak untuk total Rp 66.000', (
    tester,
  ) async {
    final sales = _Sales();
    final container = await _pumpCart(tester, sales);
    await _enterCash(tester, '65999');

    await tester.tap(_pay);
    await tester.pumpAndSettle();

    expect(
      find.text('Nominal uang diterima kurang dari total tagihan'),
      findsOneWidget,
    );
    expect(sales.calls, isEmpty);
    expect(container.read(cartProvider), cartFixtureItems);
  });

  for (final active in [false, true]) {
    testWidgets(
      'C0.7 ${active ? 'updateOrder' : 'saveOrder'} baru clear jika sukses',
      (tester) async {
        final sales = _Sales();
        final saved = _SavedOrders(active ? _order() : null);
        final container = await _pumpCart(tester, sales, saved: saved);
        final write = active
            ? ['update', 'order-lokal', cartFixtureItems]
            : ['save', 'Meja 1', cartFixtureItems];
        final writes = saved.writes.map((call) => [call.$1, call.$2, call.$3]);

        await _save(tester, active: active);
        expect(writes, [write]);
        expect(container.read(cartProvider), cartFixtureItems);
        saved.pendingWrites.single.completeError(
          const SavedOrderPersistenceException('gagal menulis'),
        );
        await tester.pumpAndSettle();
        expect(find.text('Terjadi kesalahan. Coba lagi.'), findsOneWidget);
        expect(container.read(cartProvider), cartFixtureItems);
        await _waitForErrorSnackBarToClose(tester);

        await _save(tester, active: active);
        expect(writes, [write, write]);
        expect(container.read(cartProvider), cartFixtureItems);
        saved.pendingWrites.last.complete(
          SavedOrderSaveResult(order: _order(), serverAcknowledged: false),
        );
        await tester.pumpAndSettle();

        expect(container.read(cartProvider), isEmpty);
        expect(container.read(activeSavedOrderIdProvider), isNull);
        expect(sales.calls, isEmpty);
      },
    );
  }

  testWidgets('C0.8 Batal mempertahankan isi, Kosongkan menghapus isi', (
    tester,
  ) async {
    final sales = _Sales();
    final container = await _pumpCart(tester, sales);

    await tester.tap(find.text('Hapus'));
    await tester.pumpAndSettle();
    expect(find.text('Kosongkan Keranjang?'), findsOneWidget);
    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();
    expect(container.read(cartProvider), cartFixtureItems);

    await tester.tap(find.text('Hapus'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kosongkan'));
    await tester.pumpAndSettle();
    expect(container.read(cartProvider), isEmpty);
    expect(find.text('Keranjang berhasil dikosongkan'), findsOneWidget);
    expect(sales.calls, isEmpty);
  });
}
