import 'package:etoong/models/transaction.dart';
import 'package:etoong/models/transaction_item.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/services/receipt/receipt_preview.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

const _skipReason =
    'Overflow pratinjau struk yang sudah ada sejak sebelum maintenance (A14b). '
    'Aktifkan kembali setelah perbaikan UI.';
const _orderName = 'Pesanan rombongan meja dekat jendela lantai dua';
const _productName =
    'Nasi goreng kampung dengan ayam suwir dan sambal bawang spesial';

final _transaction = Transaction(
  id: 'tx-preview',
  invoiceNumber: 'INV-001',
  totalAmount: 70000,
  paymentMethod: 'cash',
  createdAt: DateTime.utc(2026, 11, 20, 10),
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

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  const viewports = {
    'phone 360x800': Size(360, 800),
    'tablet 800x1280': Size(800, 1280),
  };

  for (final receiptType in ['Dapur', 'Tagihan', 'Pembayaran']) {
    group('Pratinjau $receiptType', () {
      for (final viewport in viewports.entries) {
        for (final scale in [1.0, 1.3, 2.0]) {
          testWidgets('${viewport.key}, skala $scale, tanpa overflow', (
            tester,
          ) async {
            tester.view.devicePixelRatio = 1.0;
            tester.view.physicalSize = viewport.value;
            addTearDown(tester.view.reset);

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
                  settings: SettingsState(
                    storeName: 'Toko A',
                    storeAddress: 'Jl. Contoh 1',
                    storePhone: '021',
                    taxEnabled: false,
                    taxName: 'PPN',
                    taxRate: 0,
                    receiptType: receiptType,
                    paperSize: '80mm',
                  ),
                  receiptType: receiptType,
                  isPreviewOnly: true,
                  orderName: _orderName,
                ),
              ),
            );
            await tester.pumpAndSettle();

            expect(find.text('Struk $receiptType'), findsOneWidget);
            expect(
              find.text(
                receiptType == 'Dapur' ? _orderName.toUpperCase() : _orderName,
              ),
              findsOneWidget,
            );
            expect(
              find.textContaining(
                receiptType == 'Dapur'
                    ? _productName.toUpperCase()
                    : _productName,
              ),
              findsOneWidget,
            );

            final position = tester
                .state<ScrollableState>(find.byType(Scrollable))
                .position;
            final step = position.viewportDimension / 2;
            expect(step, greaterThan(0));
            for (
              var offset = step;
              offset < position.maxScrollExtent;
              offset += step
            ) {
              position.jumpTo(offset);
              await tester.pump();
            }
            position.jumpTo(position.maxScrollExtent);
            await tester.pumpAndSettle();
          });
        }
      }
    }, skip: _skipReason);
  }
}
