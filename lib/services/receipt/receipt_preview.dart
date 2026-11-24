import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../utils/currency_formatter.dart';
import '../../models/transaction.dart';
import '../../models/transaction_item.dart';
import '../../providers/settings_provider.dart';
import 'receipt_widgets.dart';
import 'receipt_pdf_printer.dart';
import 'receipt_bluetooth_printer.dart';
import '../../config/app_constants.dart';
import '../../utils/date_format.dart';
import 'preview/receipt_preview_palette.dart';
import 'receipt_text.dart';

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
    String receiptType = 'Pembayaran',
    bool isPreviewOnly = false,
    String? cashierName,
    String? orderName,
  }) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => ReceiptPreviewDialog(
        transaction: transaction,
        method: method,
        settings: settings,
        receivedAmount: receivedAmount,
        changeAmount: changeAmount,
        isBill: isBill,
        receiptType: receiptType,
        isPreviewOnly: isPreviewOnly,
        cashierName: cashierName,
        orderName: orderName,
      ),
    );
  }

  /// Shows a sample receipt preview dialog for the Settings screen.
  static void showSampleReceiptDialog(
    BuildContext context,
    SettingsState settings, {
    String receiptType = 'Pembayaran',
  }) {
    if (receiptType == 'Dapur') {
      // ─── Sample Tiket Pesanan Dapur ───
      final sampleDapurItems = [
        const TransactionItem(
          id: 'sample-k1',
          transactionId: 'sample-kitchen-tx',
          productId: 'prod-1',
          productName: 'Kopi Susu Gula Aren (Less Sugar, Extra Ice)',
          productPrice: 18000,
          quantity: 2,
          subtotal: 36000,
        ),
        const TransactionItem(
          id: 'sample-k2',
          transactionId: 'sample-kitchen-tx',
          productId: 'prod-2',
          productName:
              'Nasi Goreng Spesial (Pedas Sedang, Telur Ceplok Matang)',
          productPrice: 28000,
          quantity: 1,
          subtotal: 28000,
        ),
        const TransactionItem(
          id: 'sample-k3',
          transactionId: 'sample-kitchen-tx',
          productId: 'prod-3',
          productName: 'Matcha Latte Ice (No Whipped Cream)',
          productPrice: 22000,
          quantity: 1,
          subtotal: 22000,
        ),
        const TransactionItem(
          id: 'sample-k4',
          transactionId: 'sample-kitchen-tx',
          productId: 'prod-4',
          productName: 'Kentang Goreng Keju (Saus Sambal Terpisah)',
          productPrice: 16000,
          quantity: 1,
          subtotal: 16000,
        ),
      ];

      final sampleTx = Transaction(
        id: 'sample-kitchen-tx',
        invoiceNumber: 'DAPUR #04',
        totalAmount: 102000,
        subtotalAmount: 102000,
        taxAmount: 0,
        discountAmount: 0,
        paymentMethod: 'Pesanan Dapur',
        cashierId: 'Budi Santoso',
        createdAt: DateTime.now(),
        items: sampleDapurItems,
      );

      showReceiptDialog(
        context,
        sampleTx,
        'Pesanan Dapur',
        settings,
        receiptType: 'Dapur',
        isPreviewOnly: true,
      );
      return;
    }

    if (receiptType == 'Tagihan') {
      // ─── Sample Struk Tagihan (Bill) ───
      final sampleBillItems = [
        const TransactionItem(
          id: 'sample-b1',
          transactionId: 'sample-bill-tx',
          productId: 'prod-1',
          productName: 'Kopi Susu Gula Aren',
          productPrice: 18000,
          quantity: 2,
          subtotal: 36000,
        ),
        const TransactionItem(
          id: 'sample-b2',
          transactionId: 'sample-bill-tx',
          productId: 'prod-2',
          productName: 'Nasi Goreng Spesial',
          productPrice: 28000,
          quantity: 1,
          subtotal: 28000,
        ),
        const TransactionItem(
          id: 'sample-b3',
          transactionId: 'sample-bill-tx',
          productId: 'prod-3',
          productName: 'Matcha Latte Ice',
          productPrice: 22000,
          quantity: 1,
          subtotal: 22000,
        ),
        const TransactionItem(
          id: 'sample-b4',
          transactionId: 'sample-bill-tx',
          productId: 'prod-4',
          productName: 'Kentang Goreng Keju',
          productPrice: 16000,
          quantity: 1,
          subtotal: 16000,
        ),
      ];

      const int subtotal = 102000;
      final int tax = settings.taxEnabled
          ? (subtotal * settings.taxRate / 100).round()
          : 0;
      final int total = subtotal + tax;

      final sampleTx = Transaction(
        id: 'sample-bill-tx',
        invoiceNumber: 'BILL/20261024/002',
        totalAmount: total,
        subtotalAmount: subtotal,
        taxAmount: tax,
        discountAmount: 0,
        paymentMethod: 'Belum Lunas',
        cashierId: 'Budi Santoso',
        createdAt: DateTime.now(),
        items: sampleBillItems,
      );

      showReceiptDialog(
        context,
        sampleTx,
        'Belum Lunas',
        settings,
        isBill: true,
        receiptType: 'Tagihan',
        isPreviewOnly: true,
      );
      return;
    }

    // ─── Sample Struk Pembayaran (Lunas) ───
    final sampleItems = [
      const TransactionItem(
        id: 'sample-item-1',
        transactionId: 'sample-preview-tx',
        productId: 'prod-1',
        productName: 'Kopi Susu Gula Aren',
        productPrice: 18000,
        quantity: 2,
        subtotal: 36000,
      ),
      const TransactionItem(
        id: 'sample-item-2',
        transactionId: 'sample-preview-tx',
        productId: 'prod-2',
        productName: 'Nasi Goreng Spesial',
        productPrice: 28000,
        quantity: 1,
        subtotal: 28000,
      ),
      const TransactionItem(
        id: 'sample-item-3',
        transactionId: 'sample-preview-tx',
        productId: 'prod-3',
        productName: 'Matcha Latte Ice',
        productPrice: 22000,
        quantity: 1,
        subtotal: 22000,
      ),
      const TransactionItem(
        id: 'sample-item-4',
        transactionId: 'sample-preview-tx',
        productId: 'prod-4',
        productName: 'Kentang Goreng Keju',
        productPrice: 16000,
        quantity: 1,
        subtotal: 16000,
      ),
    ];

    const int subtotal = 102000;
    final int tax = settings.taxEnabled
        ? (subtotal * settings.taxRate / 100).round()
        : 0;
    final int total = subtotal + tax;

    final sampleTx = Transaction(
      id: 'sample-preview-tx',
      invoiceNumber: 'INV/20261024/POS-0089',
      totalAmount: total,
      subtotalAmount: subtotal,
      taxAmount: tax,
      discountAmount: 0,
      paymentMethod: PaymentMethods.cashDb,
      cashierId: 'Budi Santoso',
      createdAt: DateTime.now(),
      items: sampleItems,
    );

    showReceiptDialog(
      context,
      sampleTx,
      PaymentMethods.tunaiLabel,
      settings,
      receivedAmount: 120000,
      changeAmount: (120000 - total).clamp(0, 1000000),
      isBill: false,
      receiptType: 'Pembayaran',
      isPreviewOnly: true,
    );
  }
}

class ReceiptPreviewDialog extends StatelessWidget {
  final Transaction transaction;
  final String method;
  final SettingsState settings;
  final int? receivedAmount;
  final int? changeAmount;
  final bool isBill;
  final bool isPreviewOnly;
  final String receiptType;
  final String? cashierName;
  final String? orderName;

  const ReceiptPreviewDialog({
    super.key,
    required this.transaction,
    required this.method,
    required this.settings,
    this.receivedAmount,
    this.changeAmount,
    this.isBill = false,
    this.isPreviewOnly = false,
    this.receiptType = 'Pembayaran',
    this.cashierName,
    this.orderName,
  });

  String get _effectiveType {
    if (receiptType == 'Dapur') return 'Dapur';
    if (isBill || receiptType == 'Tagihan') return 'Tagihan';
    return 'Pembayaran';
  }

  @override
  Widget build(BuildContext context) {
    final subtotal = transaction.resolvedSubtotal;
    final taxAmount = transaction.resolvedTax;
    final isPrinterConfigured =
        settings.printerMacAddress != null &&
        settings.printerMacAddress!.isNotEmpty;
    final totalItemCount = transaction.items.fold<int>(
      0,
      (sum, item) => sum + item.quantity,
    );
    final effectiveType = _effectiveType;

    // Paper width constraints
    final double maxPaperWidth = settings.paperSize == '80mm' ? 410.0 : 350.0;

    // Header badge values
    final String statusBadge;
    final Color badgeBg;
    final Color badgeBorder;
    final Color badgeTextColor;

    if (effectiveType == 'Dapur') {
      statusBadge = 'Pesanan Dapur';
      badgeBg = const Color(0xFFF8FAFC);
      badgeBorder = const Color(0xFFCBD5E1);
      badgeTextColor = ReceiptPreviewPalette.navy;
    } else if (effectiveType == 'Tagihan') {
      statusBadge = 'Belum Lunas';
      badgeBg = const Color(0xFFFFFBEB);
      badgeBorder = const Color(0xFFFDE68A);
      badgeTextColor = const Color(0xFFD97706);
    } else {
      statusBadge = 'Lunas';
      badgeBg = const Color(0xFFF0FDF4);
      badgeBorder = const Color(0xFFBBF7D0);
      badgeTextColor = const Color(0xFF16A34A);
    }

    return Dialog.fullscreen(
      backgroundColor: ReceiptPreviewPalette.bgCanvas,
      child: SafeArea(
        child: Column(
          children: [
            // ─── Header Top Bar ───
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: const BoxDecoration(
                color: ReceiptPreviewPalette.surface,
                border: Border(bottom: BorderSide(color: ReceiptPreviewPalette.border)),
              ),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(
                      Icons.close_rounded,
                      color: ReceiptPreviewPalette.navy,
                      size: 22,
                    ),
                    onPressed: () => Navigator.pop(context),
                    tooltip: 'Tutup',
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Struk $effectiveType',
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 16.5,
                            fontWeight: FontWeight.w700,
                            color: ReceiptPreviewPalette.navy,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          'Format Kertas ${settings.paperSize}',
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: ReceiptPreviewPalette.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: badgeBg,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: badgeBorder),
                    ),
                    child: Text(
                      statusBadge,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: badgeTextColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // ─── Scrollable Receipt Paper Body ───
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: maxPaperWidth),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // ─── Thermal Paper Container ───
                        Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(2),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x140F172A),
                                blurRadius: 20,
                                offset: Offset(0, 6),
                              ),
                            ],
                          ),
                          child: Column(
                            children: [
                              // Top Serrated Sawtooth Edge
                              const SawtoothEdge(
                                color: Colors.white,
                                isTop: true,
                                height: 10,
                              ),

                              // Paper Content
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 18,
                                  vertical: 14,
                                ),
                                child: effectiveType == 'Dapur'
                                    ? _buildDapurReceipt(
                                        context,
                                        totalItemCount,
                                      )
                                    : (effectiveType == 'Tagihan'
                                          ? _buildTagihanReceipt(
                                              context,
                                              subtotal,
                                              taxAmount,
                                              totalItemCount,
                                            )
                                          : _buildPembayaranReceipt(
                                              context,
                                              subtotal,
                                              taxAmount,
                                              totalItemCount,
                                            )),
                              ),

                              // Bottom Serrated Sawtooth Edge
                              const SawtoothEdge(
                                color: Colors.white,
                                isTop: false,
                                height: 10,
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 12),

                        // ─── Thermal Printer Status Bar ───
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: ReceiptPreviewPalette.surface,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: ReceiptPreviewPalette.border),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  const Icon(
                                    Icons.print_outlined,
                                    size: 16,
                                    color: ReceiptPreviewPalette.navy,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    settings.printerName?.isNotEmpty == true
                                        ? settings.printerName!
                                        : 'Printer Thermal',
                                    style: const TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: ReceiptPreviewPalette.navy,
                                    ),
                                  ),
                                ],
                              ),
                              Row(
                                children: [
                                  Container(
                                    width: 7,
                                    height: 7,
                                    decoration: BoxDecoration(
                                      color: isPrinterConfigured
                                          ? const Color(0xFF16A34A)
                                          : const Color(0xFF94A3B8),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    isPrinterConfigured
                                        ? 'Terhubung'
                                        : 'Siap Cetak',
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: isPrinterConfigured
                                          ? const Color(0xFF16A34A)
                                          : ReceiptPreviewPalette.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // ─── Fixed Bottom Actions ───
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: const BoxDecoration(
                color: ReceiptPreviewPalette.surface,
                border: Border(top: BorderSide(color: ReceiptPreviewPalette.border)),
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxPaperWidth),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Action Row 1: Cetak Thermal & Simpan PDF
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: () {
                                if (isPreviewOnly) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        isPrinterConfigured
                                            ? 'Mengirim tes cetak $effectiveType ke ${settings.printerName}...'
                                            : 'Printer bluetooth belum diatur. Menyiapkan simulasi cetak.',
                                      ),
                                    ),
                                  );
                                  if (isPrinterConfigured) {
                                    ReceiptBluetoothPrinter.printBluetooth(
                                      transaction,
                                      settings,
                                      method,
                                      subtotal,
                                      taxAmount,
                                      receivedAmount: receivedAmount,
                                      changeAmount: changeAmount,
                                      isBill: isBill,
                                      receiptType: effectiveType,
                                      cashierName: cashierName,
                                      orderName: orderName,
                                    );
                                  }
                                } else {
                                  ReceiptBluetoothPrinter.printBluetooth(
                                    transaction,
                                    settings,
                                    method,
                                    subtotal,
                                    taxAmount,
                                    receivedAmount: receivedAmount,
                                    changeAmount: changeAmount,
                                    isBill: isBill,
                                    receiptType: effectiveType,
                                    cashierName: cashierName,
                                    orderName: orderName,
                                  );
                                }
                              },
                              icon: const Icon(Icons.print_outlined, size: 18),
                              label: const Text(
                                'Cetak Thermal',
                                style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: ReceiptPreviewPalette.navy,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 13,
                                ),
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () {
                                ReceiptPdfPrinter.printPdf(
                                  transaction,
                                  settings,
                                  method,
                                  subtotal,
                                  taxAmount,
                                  receivedAmount: receivedAmount,
                                  changeAmount: changeAmount,
                                  isBill: isBill,
                                  receiptType: effectiveType,
                                  cashierName: cashierName,
                                  orderName: orderName,
                                );
                              },
                              icon: const Icon(
                                Icons.picture_as_pdf_outlined,
                                size: 18,
                                color: ReceiptPreviewPalette.navy,
                              ),
                              label: const Text(
                                'Simpan PDF',
                                style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: ReceiptPreviewPalette.navy,
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                backgroundColor: const Color(0xFFF8FAFC),
                                side: const BorderSide(color: ReceiptPreviewPalette.border),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 13,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),

                      // Action Row 2: Selesai / Tutup
                      SizedBox(
                        width: double.infinity,
                        child: TextButton.icon(
                          onPressed: () => Navigator.pop(context),
                          icon: Icon(
                            isPreviewOnly
                                ? Icons.close_rounded
                                : Icons.done_all_rounded,
                            size: 17,
                            color: ReceiptPreviewPalette.textMuted,
                          ),
                          label: Text(
                            isPreviewOnly
                                ? 'Tutup Pratinjau'
                                : 'Selesai & Transaksi Baru',
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: ReceiptPreviewPalette.textMuted,
                            ),
                          ),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── 1. STRUK DAPUR (KITCHEN ORDER TICKET) ───
  Widget _buildDapurReceipt(BuildContext context, int totalItemCount) {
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
            border: Border.all(color: ReceiptPreviewPalette.paperInk, width: 1.2),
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
                      border: Border.all(color: ReceiptPreviewPalette.paperInk, width: 1.2),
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
                    style: TextStyle(fontSize: 10, color: ReceiptPreviewPalette.paperSubInk),
                  ),
                  Text(
                    '____________________',
                    style: TextStyle(fontSize: 10, color: ReceiptPreviewPalette.paperSubInk),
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

  // ─── 2. STRUK TAGIHAN (BILL) ───
  Widget _buildTagihanReceipt(
    BuildContext context,
    int subtotal,
    int taxAmount,
    int totalItemCount,
  ) {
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
          style: const TextStyle(fontSize: 11, color: ReceiptPreviewPalette.paperSubInk),
          textAlign: TextAlign.center,
        ),
        if (settings.storePhone.isNotEmpty) ...[
          const SizedBox(height: 1),
          Text(
            'Telp: ${settings.storePhone}',
            style: const TextStyle(fontSize: 11, color: ReceiptPreviewPalette.paperSubInk),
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
              border: Border.all(color: ReceiptPreviewPalette.paperInk, width: 1.2),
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
                style: TextStyle(fontSize: 10.5, color: ReceiptPreviewPalette.paperSubInk),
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
                    style: const TextStyle(fontSize: 9.5, color: ReceiptPreviewPalette.paperSubInk),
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

  // ─── 3. STRUK PEMBAYARAN (LUNAS) ───
  Widget _buildPembayaranReceipt(
    BuildContext context,
    int subtotal,
    int taxAmount,
    int totalItemCount,
  ) {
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
          style: const TextStyle(fontSize: 11, color: ReceiptPreviewPalette.paperSubInk),
          textAlign: TextAlign.center,
        ),
        if (settings.storePhone.isNotEmpty) ...[
          const SizedBox(height: 1),
          Text(
            'Telp: ${settings.storePhone}',
            style: const TextStyle(fontSize: 11, color: ReceiptPreviewPalette.paperSubInk),
            textAlign: TextAlign.center,
          ),
        ],

        const ThermalDashedDivider(verticalPadding: 8),

        // Pembayaran Lunas Box Stamp
        Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3.5),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: ReceiptPreviewPalette.paperInk, width: 1.2),
            ),
            child: const Text(
              'BUKTI PEMBAYARAN (LUNAS)',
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
            'Kembali',
            formatCurrency(changeAmount ?? 0),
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
