import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../config/app_theme.dart';
import '../../utils/currency_formatter.dart';
import '../../models/transaction.dart';
import '../../providers/settings_provider.dart';
import 'receipt_widgets.dart';
import '../receipt_service.dart';

class ReceiptPreview {
  /// Shows a full-screen receipt preview dialog with print/done actions.
  static void showReceiptDialog(
    BuildContext context,
    Transaction transaction,
    String method,
    SettingsState settings, {
    int? receivedAmount,
    int? changeAmount,
    bool isBill = false,
  }) {
    final int subtotal = transaction.resolvedSubtotal;
    final int taxAmount = transaction.resolvedTax;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Column(
          children: [
            // Header bar
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 16, 16, 16),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back, color: Colors.black87),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    isBill
                        ? 'Tampilan Struk Tagihan'
                        : 'Tampilan Struk Pembayaran',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: Colors.black87,
                    ),
                  ),
                ],
              ),
            ),

            // Receipt body
            Expanded(
              child: Container(
                color: const Color(0xFFF7F8FA),
                padding: const EdgeInsets.all(16),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    vertical: 24,
                    horizontal: 16,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.05),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: SingleChildScrollView(
                    child: _buildReceiptContent(
                      transaction: transaction,
                      settings: settings,
                      method: method,
                      subtotal: subtotal,
                      taxAmount: taxAmount,
                      receivedAmount: receivedAmount,
                      changeAmount: changeAmount,
                      isBill: isBill,
                    ),
                  ),
                ),
              ),
            ),

            // Action buttons
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: Colors.grey.shade200)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        ReceiptService.printReceipt(
                          transaction,
                          settings,
                          method,
                          receivedAmount: receivedAmount,
                          changeAmount: changeAmount,
                          isBill: isBill,
                        );
                      },
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        side: const BorderSide(color: AppTheme.primary),
                      ),
                      child: const Text(
                        'Cetak Struk',
                        style: TextStyle(
                          color: AppTheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(ctx),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        backgroundColor: AppTheme.primary,
                        foregroundColor: Colors.white,
                      ),
                      child: const Text(
                        'Selesai',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Builds the receipt content column (shared between dialog preview).
  static Widget _buildReceiptContent({
    required Transaction transaction,
    required SettingsState settings,
    required String method,
    required int subtotal,
    required int taxAmount,
    int? receivedAmount,
    int? changeAmount,
    bool isBill = false,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Store header
        Text(
          settings.storeName.isNotEmpty ? settings.storeName : 'Etoong',
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: Colors.black87,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        if (settings.storeAddress.isNotEmpty)
          Text(
            settings.storeAddress,
            style: const TextStyle(
              fontSize: 12,
              color: Colors.black54,
              height: 1.4,
            ),
            textAlign: TextAlign.center,
          ),
        if (settings.storePhone.isNotEmpty)
          Text(
            settings.storePhone,
            style: const TextStyle(fontSize: 12, color: Colors.black54),
            textAlign: TextAlign.center,
          ),

        const SizedBox(height: 20),
        const CustomDashedDivider(),
        const SizedBox(height: 16),

        // Receipt type
        Text(
          isBill ? 'BILL TAGIHAN' : 'STRUK PEMBAYARAN',
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.2,
            color: Colors.black87,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),

        // Transaction info
        MockupReceiptRow('Metode Pembayaran', isBill ? '-' : method),
        const SizedBox(height: 8),
        MockupReceiptRow(
          'No. Pesanan',
          isBill ? '-' : transaction.invoiceNumber,
        ),
        const SizedBox(height: 8),
        MockupReceiptRow(
          isBill ? 'Tanggal Tagihan' : 'Tanggal Bayar',
          DateFormat(
            'dd MMM yyyy, HH:mm',
          ).format(transaction.createdAt.toLocal()),
        ),
        const SizedBox(height: 8),
        const MockupReceiptRow('Nama Kasir', 'Kasir'),

        const SizedBox(height: 16),
        const CustomDashedDivider(),
        const SizedBox(height: 16),

        // Items
        ...transaction.items.map(
          (item) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 28,
                  child: Text(
                    '${item.quantity}x',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Colors.black87,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    item.productName,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Colors.black87,
                      height: 1.3,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  formatCurrency(item.subtotal),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Colors.black87,
                  ),
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 4),
        const CustomDashedDivider(),
        const SizedBox(height: 16),

        // Subtotals
        MockupReceiptRow('Subtotal', formatCurrency(subtotal)),
        const SizedBox(height: 8),

        // Discount (Phase 3)
        if (transaction.discountAmount > 0) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Diskon',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: Colors.black87,
                ),
              ),
              Text(
                '- ${formatCurrency(transaction.discountAmount)}',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: Colors.black87,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
        ],

        // Tax
        MockupReceiptRow(
          taxAmount > 0
              ? 'Pajak (${settings.taxRate.toStringAsFixed(0)}%)'
              : 'Pajak',
          taxAmount > 0 ? formatCurrency(taxAmount) : 'Rp 0',
        ),
        const SizedBox(height: 8),

        const SizedBox(height: 8),
        const CustomDashedDivider(),
        const SizedBox(height: 16),

        // Grand total
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Total',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: Colors.black87,
              ),
            ),
            Text(
              formatCurrency(transaction.totalAmount),
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: Colors.black87,
              ),
            ),
          ],
        ),

        // Cash change section
        if (!isBill &&
            method == 'Tunai' &&
            receivedAmount != null &&
            changeAmount != null) ...[
          const SizedBox(height: 12),
          MockupReceiptRow('Tunai', formatCurrency(receivedAmount)),
          const SizedBox(height: 8),
          MockupReceiptRow('Kembalian', formatCurrency(changeAmount)),
        ],

        const SizedBox(height: 24),
        const CustomDashedDivider(),
        const SizedBox(height: 20),

        // Footer
        const Text(
          'Terima kasih atas pembelian Anda',
          style: TextStyle(fontSize: 12, color: Colors.black87),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Text(
          settings.storeName.isNotEmpty ? settings.storeName : 'Etoong',
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            fontStyle: FontStyle.italic,
            color: Colors.orange,
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}
