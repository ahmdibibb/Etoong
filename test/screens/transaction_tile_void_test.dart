import 'package:etoong/models/transaction.dart';
import 'package:etoong/screens/dashboard/widgets/transaction_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

Transaction _tx({required String status}) => Transaction(
  id: 'tx-1',
  invoiceNumber: 'INV-001',
  totalAmount: 25000,
  paymentMethod: 'cash',
  createdAt: DateTime.utc(2026, 11, 20, 10),
  status: status,
  voidReason: status == 'voided' ? 'Salah input' : null,
  voidedAt: status == 'voided' ? DateTime.utc(2026, 11, 20, 11) : null,
);

Future<void> _pump(WidgetTester tester, Transaction tx) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(width: 360, child: TransactionTile(transaction: tx)),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('baris void menampilkan Dibatalkan dan nominal dicoret', (
    tester,
  ) async {
    await _pump(tester, _tx(status: 'voided'));

    expect(find.text('Dibatalkan'), findsOneWidget);

    final amount = tester.widget<Text>(find.text('Rp 25.000'));
    expect(amount.style?.decoration, TextDecoration.lineThrough);
  });

  testWidgets('baris normal tidak menampilkan Dibatalkan', (tester) async {
    await _pump(tester, _tx(status: 'completed'));

    expect(find.text('Dibatalkan'), findsNothing);

    final amount = tester.widget<Text>(find.text('Rp 25.000'));
    expect(amount.style?.decoration, isNot(TextDecoration.lineThrough));
  });
}
