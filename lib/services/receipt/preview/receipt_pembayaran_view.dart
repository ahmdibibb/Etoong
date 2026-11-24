import 'package:flutter/material.dart';

import '../../../config/app_constants.dart';
import '../../../models/transaction.dart';
import '../../../providers/settings_provider.dart';
import '../../../utils/currency_formatter.dart';
import '../../../utils/date_format.dart';
import '../receipt_text.dart';
import '../receipt_widgets.dart';
import 'receipt_preview_palette.dart';

/// Bukti pembayaran lunas: daftar item, total, metode bayar, uang diterima,
/// kembalian, dan kode QR simulasi.
///
/// Dipindah apa adanya dari `_buildPembayaranReceipt` di `receipt_preview.dart`.
class ReceiptPembayaranView extends StatelessWidget {
  const ReceiptPembayaranView({
    super.key,
    required this.transaction,
    required this.method,
    required this.settings,
    required this.receivedAmount,
    required this.changeAmount,
    required this.cashierName,
    required this.orderName,
    required this.subtotal,
    required this.taxAmount,
    required this.totalItemCount,
  });

  final Transaction transaction;
  final String method;
  final SettingsState settings;
  final int? receivedAmount;
  final int? changeAmount;
  final String? cashierName;
  final String? orderName;
  final int subtotal;
  final int taxAmount;
  final int totalItemCount;

  @override
  Widget build(BuildContext context) {
    final cashBalance = changeAmount ?? 0;
    final hasCashShortfall =
        PaymentMethods.isCash(method) &&
        receivedAmount != null &&
        cashBalance < 0;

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
            child: Text(
              hasCashShortfall
                  ? 'BUKTI PEMBAYARAN'
                  : 'BUKTI PEMBAYARAN (LUNAS)',
              style: const TextStyle(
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
          'No. Struk',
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
        if (orderName?.isNotEmpty == true) ...[
          const SizedBox(height: 4),
          MockupReceiptRow(
            'Order Mode',
            orderName!,
            isBold: true,
            isMono: true,
          ),
        ],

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

        // TOTAL Row (Authentic Dark Charcoal Ink)
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'TOTAL',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: ReceiptPreviewPalette.paperInk,
                letterSpacing: 0.6,
              ),
            ),
            Text(
              formatCurrency(transaction.totalAmount),
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w900,
                color: ReceiptPreviewPalette.paperInk,
              ),
            ),
          ],
        ),

        const ThermalDashedDivider(verticalPadding: 8),

        // Payment Info
        MockupReceiptRow(
          'Metode Bayar',
          PaymentMethods.isCash(method)
              ? '${PaymentMethods.tunaiLabel} (Cash)'
              : method,
          isBold: true,
          isMono: true,
        ),
        if (PaymentMethods.isCash(method) && receivedAmount != null) ...[
          const SizedBox(height: 4),
          MockupReceiptRow(
            'Bayar (Diterima)',
            formatCurrency(receivedAmount!),
            isMono: true,
          ),
          const SizedBox(height: 4),
          MockupReceiptRow(
            hasCashShortfall ? 'Kekurangan' : 'Kembali',
            formatCurrency(cashBalance.abs()),
            isBold: true,
            isMono: true,
          ),
        ],
        if (!PaymentMethods.isCash(method)) ...[
          const SizedBox(height: 4),
          const MockupReceiptRow(
            'Status',
            'LUNAS (Ref: QRIS-902382)',
            isBold: true,
            isMono: true,
          ),
        ],

        const ThermalDashedDivider(verticalPadding: 8),

        // Footer Message
        Text(
          settings.receiptFooter.isNotEmpty
              ? settings.receiptFooter
              : 'Terima kasih atas kunjungan Anda!\nBarang yang sudah dibeli tidak dapat ditukar atau dikembalikan.',
          style: const TextStyle(
            fontSize: 11,
            color: ReceiptPreviewPalette.paperSubInk,
            height: 1.3,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 10),

        // Simulated QR Code
        ReceiptQrSimulator(
          receiptCode: 'etoong.pos/r/${transaction.invoiceNumber}',
        ),
        const SizedBox(height: 5),
        const Text(
          'Simpan struk untuk loyalty point',
          style: TextStyle(
            fontSize: 9.5,
            fontFamily: 'monospace',
            color: ReceiptPreviewPalette.paperSubInk,
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}
