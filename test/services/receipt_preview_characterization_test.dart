import 'package:etoong/models/transaction.dart';
import 'package:etoong/models/transaction_item.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/services/receipt/receipt_preview.dart';
import 'package:etoong/services/receipt/receipt_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

/// Mengunci isi struk pratinjau apa adanya sebelum `receipt_preview.dart`
/// dipecah. Setiap ekspektasi di bawah ini adalah perilaku **saat ini**, bukan
/// perilaku yang seharusnya; kalau ada yang terlihat salah, catat di laporan
/// dan jangan perbaiki di sini.

SettingsState _settings({
  bool taxEnabled = false,
  double taxRate = 0,
  String storeName = 'Toko A',
  String storeAddress = 'Jl. Contoh 1',
  String storePhone = '021',
  String receiptFooter = '',
  String bankName = '',
  String bankAccount = '',
  String bankAccountHolder = '',
}) => SettingsState(
  storeName: storeName,
  storeAddress: storeAddress,
  storePhone: storePhone,
  taxEnabled: taxEnabled,
  taxName: 'PPN',
  taxRate: taxRate,
  receiptType: 'Pembayaran',
  paperSize: '80mm',
  receiptFooter: receiptFooter,
  bankName: bankName,
  bankAccount: bankAccount,
  bankAccountHolder: bankAccountHolder,
);

/// Tiga item: satu dengan catatan dalam tanda kurung, satu memakai jalur
/// cadangan kata kunci "Nasi", satu tanpa catatan sama sekali.
Transaction _transaction({
  String invoiceNumber = 'INV-001',
  String? cashierId,
  int totalAmount = 111000,
  int? subtotalAmount = 100000,
  int? taxAmount = 11000,
  int discountAmount = 0,
  DateTime? createdAt,
}) => Transaction(
  id: 'tx-1',
  invoiceNumber: invoiceNumber,
  totalAmount: totalAmount,
  subtotalAmount: subtotalAmount,
  taxAmount: taxAmount,
  discountAmount: discountAmount,
  paymentMethod: 'cash',
  cashierId: cashierId,
  createdAt: createdAt ?? DateTime.utc(2026, 11, 20, 10),
  items: const [
    TransactionItem(
      id: 'item-1',
      transactionId: 'tx-1',
      productId: 'p-1',
      productName: 'Kopi Susu Gula Aren (Less Sugar, Extra Ice)',
      productPrice: 20000,
      quantity: 2,
      subtotal: 40000,
    ),
    TransactionItem(
      id: 'item-2',
      transactionId: 'tx-1',
      productId: 'p-2',
      productName: 'Nasi Goreng Spesial',
      productPrice: 30000,
      quantity: 1,
      subtotal: 30000,
    ),
    TransactionItem(
      id: 'item-3',
      transactionId: 'tx-1',
      productId: 'p-3',
      productName: 'Matcha Latte Ice',
      productPrice: 30000,
      quantity: 1,
      subtotal: 30000,
    ),
  ],
);

/// Melumpuhkan galat luber hanya untuk durasi test ini. Struk pratinjau memang
/// meluber di lingkungan uji (A14b, sengaja belum diperbaiki), jadi luberan
/// dibuang dan galat lain tetap diteruskan ke handler asli. Filter ini harus
/// dihapus bersama filter di `receipt_order_name_test.dart` saat A14b
/// diperbaiki.
Future<void> _pump(
  WidgetTester tester, {
  required String receiptType,
  Transaction? transaction,
  SettingsState? settings,
  String method = 'Tunai',
  int? receivedAmount,
  int? changeAmount,
  bool isBill = false,
  bool isPreviewOnly = false,
  String? cashierName,
  String? orderName,
}) async {
  tester.view.physicalSize = const Size(1000, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final previous = FlutterError.onError;
  FlutterError.onError = (details) {
    final text = details.exceptionAsString();
    if (text.contains('overflowed')) {
      return;
    }
    previous?.call(details);
  };
  addTearDown(() => FlutterError.onError = previous);

  await tester.pumpWidget(
    MaterialApp(
      home: ReceiptPreviewDialog(
        transaction: transaction ?? _transaction(),
        method: method,
        settings: settings ?? _settings(),
        receivedAmount: receivedAmount,
        changeAmount: changeAmount,
        isBill: isBill,
        isPreviewOnly: isPreviewOnly,
        receiptType: receiptType,
        cashierName: cashierName,
        orderName: orderName,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Nilai dari `MockupReceiptRow` berlabel [label]. Dipakai supaya asersi tidak
/// bergantung pada label yang kebetulan sama dengan nilai baris lain.
String _rowValue(WidgetTester tester, String label) {
  final row = tester.widget<MockupReceiptRow>(
    find.ancestor(
      of: find.text(label),
      matching: find.byType(MockupReceiptRow),
    ),
  );
  return row.value;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('struk dapur', () {
    testWidgets('judul, nomor tiket, dan nama item huruf besar tanpa catatan', (
      tester,
    ) async {
      await _pump(tester, receiptType: 'Dapur');

      expect(find.text('PESANAN DAPUR / BARISTA'), findsOneWidget);
      expect(find.text('KITCHEN ORDER TICKET'), findsOneWidget);
      expect(find.text('TIKET: INV-001'), findsOneWidget);

      // Nama bersih = kurung beserta isinya dibuang, lalu di-uppercase.
      expect(find.text('KOPI SUSU GULA AREN'), findsOneWidget);
      expect(find.text('NASI GORENG SPESIAL'), findsOneWidget);
      expect(find.text('MATCHA LATTE ICE'), findsOneWidget);
    });

    testWidgets('catatan item diambil dari kurung, kata kunci, atau kosong', (
      tester,
    ) async {
      await _pump(tester, receiptType: 'Dapur');

      // Kurung: isi kurung dipakai apa adanya.
      expect(find.text('Catatan: Less Sugar, Extra Ice'), findsOneWidget);
      // Kata kunci "Nasi": jalur cadangan saat nama tidak punya kurung.
      expect(
        find.text('Catatan: Pedas Sedang, Telur Ceplok Matang'),
        findsOneWidget,
      );
      // "Matcha" tidak punya kurung dan tidak cocok kata kunci mana pun.
      expect(find.text('Catatan: '), findsNothing);
      expect(find.textContaining('Catatan:'), findsNWidgets(2));
    });

    testWidgets('jumlah total item dihitung dari kuantitas, bukan baris', (
      tester,
    ) async {
      await _pump(tester, receiptType: 'Dapur');

      // 2 + 1 + 1 = 4, padahal barisnya hanya tiga.
      expect(_rowValue(tester, 'TOTAL ITEM PESANAN'), '4 Porsi / Menu');
    });

    testWidgets('nama pesanan tampil uppercase di kotak tiket', (tester) async {
      await _pump(tester, receiptType: 'Dapur', orderName: 'Meja 4');

      expect(find.text('MEJA 4'), findsOneWidget);
    });

    testWidgets('tanpa nama pesanan, kotak tiket hanya berisi nomor', (
      tester,
    ) async {
      await _pump(tester, receiptType: 'Dapur');

      expect(find.text('MEJA 4'), findsNothing);
      expect(find.text('TIKET: INV-001'), findsOneWidget);
    });
  });

  group('struk tagihan', () {
    testWidgets('daftar item, subtotal, pajak, dan total', (tester) async {
      await _pump(
        tester,
        receiptType: 'Tagihan',
        transaction: _transaction(),
        settings: _settings(taxEnabled: true, taxRate: 11),
      );

      expect(find.text('STRUK TAGIHAN (BILL)'), findsOneWidget);

      // Baris item memakai nama produk mentah (kurung tidak dibuang).
      expect(
        find.text('2x Kopi Susu Gula Aren (Less Sugar, Extra Ice)'),
        findsOneWidget,
      );
      expect(find.text('1x Nasi Goreng Spesial'), findsOneWidget);
      expect(find.text('@ Rp 20.000'), findsOneWidget);

      expect(_rowValue(tester, 'Subtotal (4 item)'), 'Rp 100.000');
      // Label pajak memakai settings.taxName + tarif tanpa desimal.
      expect(_rowValue(tester, 'PPN (11%)'), 'Rp 11.000');
      expect(find.text('TOTAL TAGIHAN'), findsOneWidget);
      expect(find.text('Rp 111.000'), findsOneWidget);
    });

    testWidgets('pajak disembunyikan saat tarif nol dan pajak mati', (
      tester,
    ) async {
      await _pump(
        tester,
        receiptType: 'Tagihan',
        transaction: _transaction(taxAmount: 0, totalAmount: 100000),
        settings: _settings(),
      );

      expect(find.textContaining('PPN ('), findsNothing);
      expect(_rowValue(tester, 'Subtotal (4 item)'), 'Rp 100.000');
    });

    testWidgets('baris diskon hanya muncul saat diskon lebih dari nol', (
      tester,
    ) async {
      await _pump(
        tester,
        receiptType: 'Tagihan',
        transaction: _transaction(discountAmount: 5000, totalAmount: 106000),
      );

      expect(find.text('Diskon'), findsOneWidget);
      expect(find.text('- Rp 5.000'), findsOneWidget);
    });

    testWidgets('instruksi transfer hanya muncul saat rekening terisi', (
      tester,
    ) async {
      await _pump(
        tester,
        receiptType: 'Tagihan',
        settings: _settings(
          bankName: 'BCA',
          bankAccount: '1234567890',
          bankAccountHolder: 'Toko A',
        ),
      );

      expect(find.text('Transfer: BCA 1234567890'), findsOneWidget);
      expect(find.text('a.n. Toko A'), findsOneWidget);
    });

    testWidgets('tanpa rekening, baris transfer tidak dicetak', (tester) async {
      await _pump(tester, receiptType: 'Tagihan');

      expect(find.textContaining('Transfer:'), findsNothing);
      expect(find.textContaining('a.n.'), findsNothing);
    });
  });

  group('struk pembayaran', () {
    testWidgets('metode tunai menampilkan uang diterima dan kembalian', (
      tester,
    ) async {
      await _pump(
        tester,
        receiptType: 'Pembayaran',
        method: 'Tunai',
        receivedAmount: 120000,
        changeAmount: 9000,
      );

      expect(find.text('BUKTI PEMBAYARAN (LUNAS)'), findsOneWidget);
      expect(_rowValue(tester, 'Metode Bayar'), 'Tunai (Cash)');
      expect(_rowValue(tester, 'Bayar (Diterima)'), 'Rp 120.000');
      expect(_rowValue(tester, 'Kembali'), 'Rp 9.000');
      expect(find.text('TOTAL'), findsOneWidget);
      expect(find.text('Rp 111.000'), findsOneWidget);
    });

    testWidgets('kembalian kosong dicetak sebagai nol', (tester) async {
      await _pump(
        tester,
        receiptType: 'Pembayaran',
        method: 'Tunai',
        receivedAmount: 120000,
      );

      expect(_rowValue(tester, 'Kembali'), 'Rp 0');
    });

    testWidgets('metode non-tunai memakai status lunas tetap', (tester) async {
      await _pump(tester, receiptType: 'Pembayaran', method: 'QRIS');

      expect(_rowValue(tester, 'Metode Bayar'), 'QRIS');
      expect(find.text('Bayar (Diterima)'), findsNothing);
      expect(find.text('Kembali'), findsNothing);
      expect(_rowValue(tester, 'Status'), 'LUNAS (Ref: QRIS-902382)');
    });

    testWidgets('tanpa uang diterima, baris tunai tidak dicetak', (
      tester,
    ) async {
      await _pump(tester, receiptType: 'Pembayaran', method: 'Tunai');

      expect(find.text('Bayar (Diterima)'), findsNothing);
      expect(find.text('Kembali'), findsNothing);
      expect(_rowValue(tester, 'Metode Bayar'), 'Tunai (Cash)');
    });

    testWidgets('footer memakai teks toko bila terisi', (tester) async {
      await _pump(
        tester,
        receiptType: 'Pembayaran',
        settings: _settings(
          receiptFooter: 'Terima kasih, selamat datang lagi!',
        ),
      );

      expect(find.text('Terima kasih, selamat datang lagi!'), findsOneWidget);
    });

    testWidgets('kode QR disimulasikan dari nomor invoice', (tester) async {
      await _pump(tester, receiptType: 'Pembayaran');

      expect(
        tester
            .widget<ReceiptQrSimulator>(find.byType(ReceiptQrSimulator))
            .receiptCode,
        'etoong.pos/r/INV-001',
      );
    });
  });

  group('nama kasir di semua jenis struk', () {
    testWidgets('nama kasir dipakai dan di-trim lebih dulu', (tester) async {
      await _pump(
        tester,
        receiptType: 'Dapur',
        cashierName: '  Budi Santoso  ',
        transaction: _transaction(cashierId: 'uuid-1'),
      );

      expect(_rowValue(tester, 'Server / Kasir'), 'Budi Santoso');
    });

    testWidgets('nama kosong memakai ID biasa', (tester) async {
      await _pump(
        tester,
        receiptType: 'Dapur',
        transaction: _transaction(cashierId: 'kasir-1'),
      );

      expect(_rowValue(tester, 'Server / Kasir'), 'kasir-1');
    });

    testWidgets('nama kosong dengan ID berbentuk UUID menjadi Kasir', (
      tester,
    ) async {
      await _pump(
        tester,
        receiptType: 'Dapur',
        transaction: _transaction(
          cashierId: 'a1b2c3d4-e5f6-7890-abcd-ef1234567890',
        ),
      );

      expect(_rowValue(tester, 'Server / Kasir'), 'Kasir');
    });

    testWidgets('ID kosong menjadi Kasir', (tester) async {
      await _pump(tester, receiptType: 'Dapur', transaction: _transaction());

      expect(_rowValue(tester, 'Server / Kasir'), 'Kasir');
    });

    // KARAKTERISASI: perilaku saat ini, lihat laporan. Di tagihan dan
    // pembayaran label barisnya juga "Kasir", jadi teks "Kasir" muncul dua
    // kali saat nama tidak bisa diresolusi; di dapur labelnya "Server / Kasir"
    // sehingga hanya muncul sekali.
    testWidgets('fallback Kasir muncul di ketiga jenis struk', (tester) async {
      await _pump(tester, receiptType: 'Dapur');
      expect(find.text('Kasir'), findsOneWidget);

      await _pump(tester, receiptType: 'Tagihan');
      expect(find.text('Kasir'), findsNWidgets(2));

      await _pump(tester, receiptType: 'Pembayaran');
      expect(find.text('Kasir'), findsNWidgets(2));
    });

    testWidgets('ID dan nama sama-sama kosong di tagihan dan pembayaran', (
      tester,
    ) async {
      await _pump(tester, receiptType: 'Tagihan');
      expect(find.text('BELUM LUNAS'), findsOneWidget);

      await _pump(tester, receiptType: 'Pembayaran');
      expect(find.text('LUNAS (Ref: QRIS-902382)'), findsNothing);
      expect(_rowValue(tester, 'Metode Bayar'), 'Tunai (Cash)');
    });
  });

  group('baris nama pesanan', () {
    testWidgets('tagihan menampilkan Order Mode saat nama pesanan ada', (
      tester,
    ) async {
      await _pump(tester, receiptType: 'Tagihan', orderName: 'Meja 4');

      expect(_rowValue(tester, 'Order Mode'), 'Meja 4');
    });

    testWidgets('tagihan tanpa nama pesanan tidak punya Order Mode', (
      tester,
    ) async {
      await _pump(tester, receiptType: 'Tagihan');

      expect(find.text('Order Mode'), findsNothing);
    });

    testWidgets('pembayaran menampilkan Order Mode saat nama pesanan ada', (
      tester,
    ) async {
      await _pump(tester, receiptType: 'Pembayaran', orderName: 'Meja 4');

      expect(_rowValue(tester, 'Order Mode'), 'Meja 4');
    });

    testWidgets('pembayaran tanpa nama pesanan tidak punya Order Mode', (
      tester,
    ) async {
      await _pump(tester, receiptType: 'Pembayaran');

      expect(find.text('Order Mode'), findsNothing);
      expect(find.textContaining('Dine In'), findsNothing);
    });
  });

  group('kerangka dialog', () {
    testWidgets('judul dan format kertas mengikuti settings', (tester) async {
      await _pump(tester, receiptType: 'Pembayaran');

      expect(find.text('Struk Pembayaran'), findsOneWidget);
      expect(find.text('Format Kertas 80mm'), findsOneWidget);
    });

    testWidgets('format kertas mengikuti ukuran 58mm', (tester) async {
      // Nilai paperSize dioper sebagai parameter ke bar atas, bukan dibaca dari
      // settings di dalam widget, jadi teks hasilnya harus tetap sama persis.
      await _pump(
        tester,
        receiptType: 'Pembayaran',
        settings: SettingsState(
          storeName: 'Toko A',
          storeAddress: 'Jl. Contoh 1',
          storePhone: '021',
          taxEnabled: false,
          taxName: 'PPN',
          taxRate: 0,
          receiptType: 'Pembayaran',
          paperSize: '58mm',
        ),
      );

      expect(find.text('Format Kertas 58mm'), findsOneWidget);
      expect(find.textContaining('Format Kertas'), findsOneWidget);
    });

    testWidgets('lencana status mengikuti jenis struk', (tester) async {
      await _pump(tester, receiptType: 'Dapur');
      expect(find.text('Pesanan Dapur'), findsOneWidget);

      await _pump(tester, receiptType: 'Tagihan');
      expect(find.text('Belum Lunas'), findsOneWidget);

      await _pump(tester, receiptType: 'Pembayaran');
      expect(find.text('Lunas'), findsOneWidget);
    });

    // KARAKTERISASI: perilaku saat ini, lihat laporan. `receiptType: 'Tagihan'`
    // dan `isBill: true` sama-sama memilih struk tagihan.
    testWidgets('isBill tanpa receiptType tetap menghasilkan struk tagihan', (
      tester,
    ) async {
      await _pump(tester, receiptType: 'Pembayaran', isBill: true);

      expect(find.text('Struk Tagihan'), findsOneWidget);
      expect(find.text('STRUK TAGIHAN (BILL)'), findsOneWidget);
    });

    testWidgets('pratinjau saja memakai label tombol tutup pratinjau', (
      tester,
    ) async {
      await _pump(tester, receiptType: 'Pembayaran', isPreviewOnly: true);

      expect(find.text('Tutup Pratinjau'), findsOneWidget);
      expect(find.text('Selesai & Transaksi Baru'), findsNothing);
    });

    testWidgets('dialog biasa memakai label selesai transaksi baru', (
      tester,
    ) async {
      await _pump(tester, receiptType: 'Pembayaran');

      expect(find.text('Selesai & Transaksi Baru'), findsOneWidget);
      expect(find.text('Tutup Pratinjau'), findsNothing);
    });

    testWidgets('status printer mengikuti printerMacAddress', (tester) async {
      await _pump(tester, receiptType: 'Pembayaran');
      expect(find.text('Printer Thermal'), findsOneWidget);
      expect(find.text('Siap Cetak'), findsOneWidget);

      await _pump(
        tester,
        receiptType: 'Pembayaran',
        settings: SettingsState(
          storeName: 'Toko A',
          storeAddress: 'Jl. Contoh 1',
          storePhone: '021',
          taxEnabled: false,
          taxName: 'PPN',
          taxRate: 0,
          receiptType: 'Pembayaran',
          paperSize: '80mm',
          printerName: 'Printer Kasir',
          printerMacAddress: '00:11:22:33:44:55',
        ),
      );
      expect(find.text('Printer Kasir'), findsOneWidget);
      expect(find.text('Terhubung'), findsOneWidget);
    });

    testWidgets('tombol cetak dan simpan PDF tersedia', (tester) async {
      await _pump(tester, receiptType: 'Pembayaran');

      expect(find.text('Cetak Thermal'), findsOneWidget);
      expect(find.text('Simpan PDF'), findsOneWidget);
      expect(find.byTooltip('Tutup'), findsOneWidget);
    });
  });
}
