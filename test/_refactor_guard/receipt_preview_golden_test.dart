import 'package:etoong/models/transaction.dart';
import 'package:etoong/models/transaction_item.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/services/receipt/receipt_preview.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

/// Pengaman sementara untuk pemecahan `receipt_preview.dart`.
///
/// Dua hal dikunci di sini:
/// 1. Golden gambar seluruh dialog per jenis struk x viewport x skala teks.
/// 2. Daftar pesan overflow yang **direkam**, bukan ditolak (D2: A14b tidak
///    diperbaiki dalam pekerjaan ini). Setelah refactor daftarnya harus sama
///    persis, jadi pemindahan widget tidak boleh mengubah satu piksel pun.
///
/// Pesan overflow tidak memuat path file, jadi tidak terpengaruh pemindahan
/// kode ke file lain.
const _orderName = 'Pesanan rombongan meja dekat jendela lantai dua';
const _productName =
    'Nasi goreng kampung dengan ayam suwir dan sambal bawang spesial';

/// Baseline diukur pada commit baseline `refactor/receipt-preview`, bukan
/// dikarang: 18 dari 18 kombinasi memang meluber.
const _baselineOverflows = <String, List<String>>{
  'Dapur|phone|1.0': [
    'A RenderFlex overflowed by 31 pixels on the right.',
    'A RenderFlex overflowed by 52 pixels on the right.',
    'A RenderFlex overflowed by 85 pixels on the right.',
  ],
  'Dapur|phone|1.3': [
    'A RenderFlex overflowed by 118 pixels on the right.',
    'A RenderFlex overflowed by 141 pixels on the right.',
    'A RenderFlex overflowed by 190 pixels on the right.',
    'A RenderFlex overflowed by 49 pixels on the right.',
  ],
  'Dapur|phone|2.0': [
    'A RenderFlex overflowed by 225 pixels on the right.',
    'A RenderFlex overflowed by 321 pixels on the right.',
    'A RenderFlex overflowed by 349 pixels on the right.',
    'A RenderFlex overflowed by 435 pixels on the right.',
    'A RenderFlex overflowed by 52 pixels on the right.',
    'A RenderFlex overflowed by 72 pixels on the bottom.',
    'A RenderFlex overflowed by 84 pixels on the right.',
  ],
  'Dapur|tablet|1.0': ['A RenderFlex overflowed by 2.8 pixels on the right.'],
  'Dapur|tablet|1.3': [
    'A RenderFlex overflowed by 108 pixels on the right.',
    'A RenderFlex overflowed by 36 pixels on the right.',
    'A RenderFlex overflowed by 59 pixels on the right.',
  ],
  'Dapur|tablet|2.0': [
    'A RenderFlex overflowed by 1.5 pixels on the right.',
    'A RenderFlex overflowed by 143 pixels on the right.',
    'A RenderFlex overflowed by 239 pixels on the right.',
    'A RenderFlex overflowed by 267 pixels on the right.',
    'A RenderFlex overflowed by 353 pixels on the right.',
  ],
  'Tagihan|phone|1.0': [
    'A RenderFlex overflowed by 292 pixels on the right.',
    'A RenderFlex overflowed by 31 pixels on the right.',
    'A RenderFlex overflowed by 49 pixels on the right.',
  ],
  'Tagihan|phone|1.3': [
    'A RenderFlex overflowed by 1.3 pixels on the right.',
    'A RenderFlex overflowed by 118 pixels on the right.',
    'A RenderFlex overflowed by 148 pixels on the right.',
    'A RenderFlex overflowed by 461 pixels on the right.',
  ],
  'Tagihan|phone|2.0': [
    'A RenderFlex overflowed by 153 pixels on the right.',
    'A RenderFlex overflowed by 321 pixels on the right.',
    'A RenderFlex overflowed by 380 pixels on the right.',
    'A RenderFlex overflowed by 5.8 pixels on the right.',
    'A RenderFlex overflowed by 72 pixels on the bottom.',
    'A RenderFlex overflowed by 856 pixels on the right.',
  ],
  'Tagihan|tablet|1.0': ['A RenderFlex overflowed by 210 pixels on the right.'],
  'Tagihan|tablet|1.3': [
    'A RenderFlex overflowed by 36 pixels on the right.',
    'A RenderFlex overflowed by 379 pixels on the right.',
    'A RenderFlex overflowed by 66 pixels on the right.',
  ],
  'Tagihan|tablet|2.0': [
    'A RenderFlex overflowed by 239 pixels on the right.',
    'A RenderFlex overflowed by 298 pixels on the right.',
    'A RenderFlex overflowed by 71 pixels on the right.',
    'A RenderFlex overflowed by 774 pixels on the right.',
  ],
  'Pembayaran|phone|1.0': [
    'A RenderFlex overflowed by 292 pixels on the right.',
    'A RenderFlex overflowed by 31 pixels on the right.',
  ],
  'Pembayaran|phone|1.3': [
    'A RenderFlex overflowed by 1.3 pixels on the right.',
    'A RenderFlex overflowed by 118 pixels on the right.',
    'A RenderFlex overflowed by 27 pixels on the right.',
    'A RenderFlex overflowed by 461 pixels on the right.',
  ],
  'Pembayaran|phone|2.0': [
    'A RenderFlex overflowed by 153 pixels on the right.',
    'A RenderFlex overflowed by 195 pixels on the right.',
    'A RenderFlex overflowed by 321 pixels on the right.',
    'A RenderFlex overflowed by 7.0 pixels on the right.',
    'A RenderFlex overflowed by 856 pixels on the right.',
  ],
  'Pembayaran|tablet|1.0': [
    'A RenderFlex overflowed by 210 pixels on the right.',
  ],
  'Pembayaran|tablet|1.3': [
    'A RenderFlex overflowed by 36 pixels on the right.',
    'A RenderFlex overflowed by 379 pixels on the right.',
  ],
  'Pembayaran|tablet|2.0': [
    'A RenderFlex overflowed by 113 pixels on the right.',
    'A RenderFlex overflowed by 239 pixels on the right.',
    'A RenderFlex overflowed by 71 pixels on the right.',
    'A RenderFlex overflowed by 774 pixels on the right.',
  ],
};

final _transaction = Transaction(
  id: 'tx-preview',
  invoiceNumber: 'INV-001',
  totalAmount: 70000,
  paymentMethod: 'cash',
  cashierId: 'kasir-1',
  createdAt: DateTime.utc(2026, 1, 15, 10),
  items: const [
    TransactionItem(
      id: 'item-preview',
      transactionId: 'tx-preview',
      productId: 'product-preview',
      productName: _productName,
      quantity: 2,
      productPrice: 35000,
      subtotal: 70000,
    ),
  ],
);

SettingsState _settings() => SettingsState(
  storeName: 'Toko A',
  storeAddress: 'Jl. Contoh 1',
  storePhone: '021',
  taxEnabled: false,
  taxName: 'PPN',
  taxRate: 0,
  receiptType: 'Pembayaran',
  paperSize: '80mm',
);

String _slug(String receiptType) => switch (receiptType) {
  'Dapur' => 'dapur',
  'Tagihan' => 'tagihan',
  _ => 'pembayaran',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  const viewports = {'phone': Size(360, 800), 'tablet': Size(800, 1280)};

  for (final receiptType in ['Dapur', 'Tagihan', 'Pembayaran']) {
    for (final viewport in viewports.entries) {
      for (final scale in [1.0, 1.3, 2.0]) {
        final caseKey = '$receiptType|${viewport.key}|$scale';
        final slug = '${_slug(receiptType)}_${viewport.key}_$scale';

        testWidgets('$caseKey: golden dan baseline overflow tetap', (
          tester,
        ) async {
          tester.view.devicePixelRatio = 1.0;
          tester.view.physicalSize = viewport.value;
          addTearDown(tester.view.reset);

          final overflows = <String>[];
          final previous = FlutterError.onError;
          FlutterError.onError = (details) {
            final text = details.exceptionAsString();
            if (text.contains('overflowed')) {
              overflows.add(text.split('\n').first);
            } else {
              previous?.call(details);
            }
          };
          try {
            await tester.pumpWidget(
              MaterialApp(
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!,
                ),
                home: ReceiptPreviewDialog(
                  transaction: _transaction,
                  method: 'Tunai',
                  settings: _settings(),
                  receiptType: receiptType,
                  isPreviewOnly: true,
                  orderName: _orderName,
                ),
              ),
            );
            // Bukan pumpAndSettle: pada viewport kecil dengan overflow aktif,
            // pumpAndSettle tidak pernah tenang. Dialog.fullscreen selesai
            // bertransisi jauh di bawah 300 ms.
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 300));

            await expectLater(
              find.byType(ReceiptPreviewDialog),
              matchesGoldenFile('goldens/$slug.png'),
            );
          } finally {
            FlutterError.onError = previous;
          }

          overflows.sort();
          expect(overflows, equals(_baselineOverflows[caseKey]));
        });
      }
    }
  }
}
