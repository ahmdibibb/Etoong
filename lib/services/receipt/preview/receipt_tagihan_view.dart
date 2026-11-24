import 'package:flutter/material.dart';

import '../../../models/transaction.dart';
import '../../../providers/settings_provider.dart';
import '../../../utils/currency_formatter.dart';
import '../../../utils/date_format.dart';
import '../receipt_text.dart';
import '../receipt_widgets.dart';
import 'receipt_preview_palette.dart';

/// Struk tagihan: daftar item, subtotal, pajak, total, dan instruksi
/// pembayaran untuk pesanan yang belum lunas.
///
/// Dipindah apa adanya dari `_buildTagihanReceipt` di `receipt_preview.dart`.
class ReceiptTagihanView extends StatelessWidget {
  const ReceiptTagihanView({
    super.key,
    required this.transaction,
    required this.settings,
    required this.cashierName,
    required this.orderName,
    required this.subtotal,
    required this.taxAmount,
    required this.totalItemCount,
  });

  final Transaction transaction;
  final SettingsState settings;
  final String? cashierName;
  final String? orderName;
  final int subtotal;
  final int taxAmount;
  final int totalItemCount;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Store Header Profile
        Center(
          child: Text(
            settings.storeName.isNotEmpty
                ? settings.storeName.toUpperCase()
                : 'ETOONG COFFEE & EATERY',
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w900,
              color: ReceiptPreviewPalette.paperInk,
              letterSpacing: 0.6,
            ),
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          settings.storeAddress.isNotEmpty
              ? settings.storeAddress
              : 'Jl. Sudirman No. 42, Senayan, Jakarta Selatan',
          style: const TextStyle(
            fontSize: 11,
            color: ReceiptPreviewPalette.paperSubInk,
          ),
          textAlign: TextAlign.center,
        ),
        if (settings.storePhone.isNotEmpty) ...[
          const SizedBox(height: 1),
          Text(
            'Telp: ${settings.storePhone}',
            style: const TextStyle(
              fontSize: 11,
              color: ReceiptPreviewPalette.paperSubInk,
            ),
            textAlign: TextAlign.center,
          ),
        ],

        const ThermalDashedDivider(verticalPadding: 8),

        // Tagihan Stamp
        Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3.5),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(4),
              border: Border.all(
                color: ReceiptPreviewPalette.paperInk,
                width: 1.2,
              ),
            ),
            child: const Text(
              'STRUK TAGIHAN (BILL)',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: ReceiptPreviewPalette.paperInk,
                letterSpacing: 0.8,
                fontFamily: 'monospace',
              ),
            ),
          ),
        ),

        const ThermalDashedDivider(verticalPadding: 8),

        MockupReceiptRow(
          'No. Tagihan',
          transaction.invoiceNumber,
          isBold: true,
          isMono: true,
        ),
        const SizedBox(height: 4),
        MockupReceiptRow(
          'Waktu',
          AppDateFormat.dateTimeShort.format(transaction.createdAt.toLocal()),
          isMono: true,
        ),
        const SizedBox(height: 4),
        MockupReceiptRow(
          'Kasir',
          resolveReceiptCashierName(transaction.cashierId, cashierName),
          isMono: true,
        ),
        const SizedBox(height: 4),
        if (orderName?.isNotEmpty == true) ...[
          MockupReceiptRow(
            'Order Mode',
            orderName!,
            isBold: true,
            isMono: true,
          ),
          const SizedBox(height: 4),
        ],
        const MockupReceiptRow(
          'Status',
          'BELUM LUNAS',
          isBold: true,
          isMono: true,
          valueColor: Color(0xFFD97706),
        ),

        const ThermalDashedDivider(verticalPadding: 8),

        // Items Breakdown
        ...transaction.items.map(
          (item) => Padding(
            padding: const EdgeInsets.only(bottom: 7),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        '${item.quantity}x ${item.productName}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: ReceiptPreviewPalette.paperInk,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      formatCurrency(item.subtotal),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: ReceiptPreviewPalette.paperInk,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 1),
                Padding(
                  padding: const EdgeInsets.only(left: 14),
                  child: Text(
                    '@ ${formatCurrency(item.productPrice)}',
                    style: const TextStyle(
                      fontSize: 11,
                      color: ReceiptPreviewPalette.paperSubInk,
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),

        const ThermalDashedDivider(verticalPadding: 8),

        MockupReceiptRow(
          'Subtotal ($totalItemCount item)',
          formatCurrency(subtotal),
          isMono: true,
        ),
        if (transaction.discountAmount > 0) ...[
          const SizedBox(height: 4),
          MockupReceiptRow(
            'Diskon',
            '- ${formatCurrency(transaction.discountAmount)}',
            isMono: true,
            valueColor: const Color(0xFFDC2626),
          ),
        ],
        if (taxAmount > 0 || settings.taxEnabled) ...[
          const SizedBox(height: 4),
          MockupReceiptRow(
            '${settings.taxName.isNotEmpty ? settings.taxName : 'Pajak'} (${settings.taxRate.toStringAsFixed(0)}%)',
            formatCurrency(taxAmount),
            isMono: true,
          ),
        ],

        const ThermalDashedDivider(verticalPadding: 8),

        // Total Tagihan Row (Authentic Dark Charcoal Ink)
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'TOTAL TAGIHAN',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: ReceiptPreviewPalette.paperInk,
                letterSpacing: 0.6,
              ),
            ),
            Text(
              formatCurrency(transaction.totalAmount),
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: ReceiptPreviewPalette.paperInk,
              ),
            ),
          ],
        ),

        const ThermalDashedDivider(verticalPadding: 8),

        // Payment Instruction Box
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
              const Text(
                'Instruksi Pembayaran:',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: ReceiptPreviewPalette.paperInk,
                ),
              ),
              const SizedBox(height: 3),
              const Text(
                'Silakan lakukan pembayaran di Kasir.',
                style: TextStyle(
                  fontSize: 10.5,
                  color: ReceiptPreviewPalette.paperSubInk,
                ),
              ),
              if (settings.bankName.isNotEmpty &&
                  settings.bankAccount.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(
                  'Transfer: ${settings.bankName} ${settings.bankAccount}',
                  style: const TextStyle(
                    fontSize: 10,
                    color: ReceiptPreviewPalette.paperInk,
                    fontFamily: 'monospace',
                  ),
                ),
                if (settings.bankAccountHolder.isNotEmpty)
                  Text(
                    'a.n. ${settings.bankAccountHolder}',
                    style: const TextStyle(
                      fontSize: 9.5,
                      color: ReceiptPreviewPalette.paperSubInk,
                    ),
                  ),
              ],
              const SizedBox(height: 3),
              const Text(
                '* Struk ini bukan bukti pembayaran sah (Belum Lunas)',
                style: TextStyle(
                  fontSize: 9.5,
                  fontStyle: FontStyle.italic,
                  color: Color(0xFFD97706),
                ),
              ),
            ],
          ),
        ),

        const ThermalDashedDivider(verticalPadding: 8),

        // Footer Message
        Text(
          settings.receiptFooter.isNotEmpty
              ? settings.receiptFooter
              : 'Harap periksa kembali pesanan Anda sebelum membayar.\nTerima kasih atas kunjungan Anda!',
          style: const TextStyle(
            fontSize: 11,
            color: ReceiptPreviewPalette.paperSubInk,
            height: 1.3,
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}
