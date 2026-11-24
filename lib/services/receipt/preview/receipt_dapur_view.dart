import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../models/transaction.dart';
import '../receipt_text.dart';
import '../receipt_widgets.dart';
import 'receipt_preview_palette.dart';

/// Tiket pesanan dapur: jumlah porsi dan catatan lebih penting daripada harga,
/// jadi struk ini sengaja tidak mencetak harga sama sekali.
///
/// Dipindah apa adanya dari `_buildDapurReceipt` di `receipt_preview.dart`.
class ReceiptDapurView extends StatelessWidget {
  const ReceiptDapurView({
    super.key,
    required this.transaction,
    required this.cashierName,
    required this.orderName,
    required this.totalItemCount,
  });

  final Transaction transaction;
  final String? cashierName;
  final String? orderName;
  final int totalItemCount;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Center(
          child: Text(
            'PESANAN DAPUR / BARISTA',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w900,
              color: ReceiptPreviewPalette.paperInk,
              letterSpacing: 0.8,
              fontFamily: 'monospace',
            ),
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: 2),
        const Center(
          child: Text(
            'KITCHEN ORDER TICKET',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: ReceiptPreviewPalette.paperSubInk,
              letterSpacing: 0.8,
              fontFamily: 'monospace',
            ),
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: 8),

        // Table & Ticket Box (Clean POS style without em dash)
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 10),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(
              color: ReceiptPreviewPalette.paperInk,
              width: 1.2,
            ),
          ),
          child: Column(
            children: [
              if (orderName?.isNotEmpty == true)
                Text(
                  orderName!.toUpperCase(),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                    color: ReceiptPreviewPalette.paperInk,
                    letterSpacing: 0.8,
                  ),
                  textAlign: TextAlign.center,
                ),
              if (orderName?.isNotEmpty == true) const SizedBox(height: 2),
              Text(
                'TIKET: ${transaction.invoiceNumber}',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: ReceiptPreviewPalette.paperSubInk,
                  fontFamily: 'monospace',
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),

        const ThermalDashedDivider(verticalPadding: 8),

        MockupReceiptRow(
          'No. Pesanan',
          transaction.invoiceNumber,
          isBold: true,
          isMono: true,
        ),
        const SizedBox(height: 4),
        MockupReceiptRow(
          'Waktu Masuk',
          DateFormat(
            'dd MMM yyyy, HH:mm:ss',
          ).format(transaction.createdAt.toLocal()),
          isMono: true,
        ),
        const SizedBox(height: 4),
        MockupReceiptRow(
          'Server / Kasir',
          resolveReceiptCashierName(transaction.cashierId, cashierName),
          isMono: true,
        ),

        const ThermalDashedDivider(verticalPadding: 8),

        // Kitchen Items List (QTY & Notes prioritized, NO PRICES)
        ...transaction.items.map((item) {
          final note = extractReceiptItemNote(item.productName);
          final cleanName = extractReceiptCleanName(item.productName);
          return Padding(
            padding: const EdgeInsets.only(bottom: 9),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: ReceiptPreviewPalette.paperInk,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        '${item.quantity}x',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        cleanName.toUpperCase(),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: ReceiptPreviewPalette.paperInk,
                          height: 1.2,
                        ),
                      ),
                    ),
                  ],
                ),
                if (note.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Padding(
                    padding: const EdgeInsets.only(left: 32),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2.5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(3),
                        border: Border.all(color: const Color(0xFFCBD5E1)),
                      ),
                      child: Text(
                        'Catatan: $note',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: ReceiptPreviewPalette.paperSubInk,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          );
        }),

        const ThermalDashedDivider(verticalPadding: 8),

        MockupReceiptRow(
          'TOTAL ITEM PESANAN',
          '$totalItemCount Porsi / Menu',
          isBold: true,
          isMono: true,
          fontSize: 13,
        ),

        const ThermalDashedDivider(verticalPadding: 8),

        // Kitchen Checklist box
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: const Color(0xFFCBD5E1)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: ReceiptPreviewPalette.paperInk,
                        width: 1.2,
                      ),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'Selesai Dimasak & Siap Saji',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: ReceiptPreviewPalette.paperInk,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Koki / Barista:',
                    style: TextStyle(
                      fontSize: 10,
                      color: ReceiptPreviewPalette.paperSubInk,
                    ),
                  ),
                  Text(
                    '____________________',
                    style: TextStyle(
                      fontSize: 10,
                      color: ReceiptPreviewPalette.paperSubInk,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        const SizedBox(height: 8),
        const Center(
          child: Text(
            '*** HARAP SEGERA DIPROSES ***',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: ReceiptPreviewPalette.paperSubInk,
              letterSpacing: 0.8,
              fontFamily: 'monospace',
            ),
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }
}
