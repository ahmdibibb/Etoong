import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/models/transaction.dart';
import 'package:etoong/screens/pos/cart_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'presenter menerima transaksi canonical server tanpa rekonstruksi',
    (tester) async {
      final serverTransaction = Transaction(
        id: 'tx-server',
        invoiceNumber: 'INV-SERVER',
        subtotalAmount: 120000,
        discountAmount: 20000,
        taxAmount: 0,
        totalAmount: 100000,
        paymentMethod: 'Cash',
        createdAt: DateTime.utc(2026, 11, 11),
      );
      Transaction? presentedTransaction;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              return TextButton(
                onPressed: () => presentCanonicalCheckoutReceipt(
                  context: context,
                  serverTransaction: serverTransaction,
                  method: 'Tunai',
                  settings: SettingsState.initial(),
                  presenter:
                      (
                        context,
                        transaction,
                        method,
                        settings, {
                        receivedAmount,
                        changeAmount,
                        isBill = false,
                        receiptType = 'Pembayaran',
                        isPreviewOnly = false,
                        cashierName,
                        orderName,
                      }) {
                        presentedTransaction = transaction;
                      },
                ),
                child: const Text('Tampilkan receipt'),
              );
            },
          ),
        ),
      );
      await tester.tap(find.text('Tampilkan receipt'));

      expect(identical(presentedTransaction, serverTransaction), isTrue);
      expect(presentedTransaction?.subtotalAmount, 120000);
      expect(presentedTransaction?.discountAmount, 20000);
      expect(presentedTransaction?.taxAmount, 0);
      expect(presentedTransaction?.totalAmount, 100000);
    },
  );
}
