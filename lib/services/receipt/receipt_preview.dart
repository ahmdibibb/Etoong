import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../utils/currency_formatter.dart';
import '../../models/transaction.dart';
import '../../models/transaction_item.dart';
import '../../providers/settings_provider.dart';
import 'receipt_widgets.dart';
import 'receipt_pdf_printer.dart';
import 'receipt_bluetooth_printer.dart';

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
      paymentMethod: 'Tunai',
      cashierId: 'Budi Santoso',
      createdAt: DateTime.now(),
      items: sampleItems,
    );

    showReceiptDialog(
      context,
      sampleTx,
      'Tunai',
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
  });

  static const Color stitchPrimary = Color(0xFF006782);
  static const Color stitchSurface = Color(0xFFF6FAFF);
  static const Color stitchTextDark = Color(0xFF0E1D27);
  static const Color stitchTextMuted = Color(0xFF556066);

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

    // Theme tokens based on receipt type
    final Color headerBannerBg;
    final Color headerAccentColor;
    final IconData headerIcon;
    final String headerTitle;
    final String headerSubtitle;
    final String statusBadge;
    final Color badgeBg;
    final Color badgeTextColor;

    if (effectiveType == 'Dapur') {
      headerBannerBg = const Color(0xFFEDE9FE);
      headerAccentColor = const Color(0xFF7C3AED);
      headerIcon = Icons.soup_kitchen_rounded;
      headerTitle = isPreviewOnly
          ? 'Pratinjau Struk Dapur'
          : 'Pesanan Masuk Dapur';
      headerSubtitle = 'Tiket pesanan untuk koki & barista';
      statusBadge = 'Dapur / KOT';
      badgeBg = const Color(0xFFDDD6FE);
      badgeTextColor = const Color(0xFF6D28D9);
    } else if (effectiveType == 'Tagihan') {
      headerBannerBg = const Color(0xFFFEF9C3);
      headerAccentColor = const Color(0xFFCA8A04);
      headerIcon = Icons.request_quote_rounded;
      headerTitle = isPreviewOnly
          ? 'Pratinjau Struk Tagihan'
          : 'Tagihan Sementara (Bill)';
      headerSubtitle = 'Menunggu pembayaran di kasir';
      statusBadge = 'Belum Lunas';
      badgeBg = const Color(0xFFFEF08A);
      badgeTextColor = const Color(0xFF854D0E);
    } else {
      headerBannerBg = const Color(0xFFDCFCE7);
      headerAccentColor = const Color(0xFF16A34A);
      headerIcon = Icons.check_circle_rounded;
      headerTitle = isPreviewOnly
          ? 'Pratinjau Struk Pembayaran'
          : 'Transaksi Berhasil';
      headerSubtitle = transaction.cashierId?.isNotEmpty == true
          ? 'Kasir: ${transaction.cashierId}'
          : 'Kasir Utama';
      statusBadge = 'Lunas';
      badgeBg = const Color(0xFFBBF7D0);
      badgeTextColor = const Color(0xFF15803D);
    }

    // Adapt container width according to paper size (58mm vs 80mm)
    final double maxPaperWidth = settings.paperSize == '80mm' ? 410.0 : 350.0;

    return Dialog.fullscreen(
      backgroundColor: stitchSurface,
      child: SafeArea(
        child: Column(
          children: [
            // ─── Header Top Bar ───
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: stitchSurface,
                border: Border(
                  bottom: BorderSide(
                    color: const Color(0xFFBEC8CE).withValues(alpha: 0.25),
                  ),
                ),
              ),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(
                      Icons.close,
                      color: stitchTextDark,
                      size: 24,
                    ),
                    onPressed: () => Navigator.pop(context),
                    tooltip: 'Tutup',
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Struk $effectiveType',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: stitchTextDark,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),

            // ─── Scrollable Body ───
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: maxPaperWidth),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Status announcement banner
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          margin: const EdgeInsets.only(bottom: 16),
                          decoration: BoxDecoration(
                            color: headerBannerBg,
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: [
                              BoxShadow(
                                color: headerAccentColor.withValues(
                                  alpha: 0.08,
                                ),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 30,
                                height: 30,
                                decoration: BoxDecoration(
                                  color: headerAccentColor,
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  headerIcon,
                                  color: Colors.white,
                                  size: 18,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      headerTitle,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                        color: stitchTextDark,
                                      ),
                                    ),
                                    Text(
                                      headerSubtitle,
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: stitchTextMuted,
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
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  statusBadge,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: badgeTextColor,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        // ─── Thermal Paper Container ───
                        Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(4),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.08),
                                blurRadius: 18,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: Column(
                            children: [
                              // Top Serrated Sawtooth Edge
                              const SawtoothEdge(
                                color: Colors.white,
                                isTop: true,
                                height: 11,
                              ),

                              // Paper Content
                              Container(
                                color: Colors.white,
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
                                height: 11,
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 14),

                        // ─── Thermal Printer Status Bar ───
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.02),
                                blurRadius: 4,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.print,
                                      size: 18,
                                      color: headerAccentColor,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        settings.printerName?.isNotEmpty == true
                                            ? settings.printerName!
                                            : 'Printer Thermal',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: stitchTextDark,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: const Color(0xFFE2E8F0),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 6,
                                      height: 6,
                                      decoration: BoxDecoration(
                                        color: isPrinterConfigured
                                            ? const Color(0xFF10B981)
                                            : Colors.grey,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      isPrinterConfigured
                                          ? 'Terhubung'
                                          : 'Siap Cetak',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w600,
                                        color: isPrinterConfigured
                                            ? const Color(0xFF15803D)
                                            : Colors.grey.shade700,
                                      ),
                                    ),
                                  ],
                                ),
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
              decoration: BoxDecoration(
                color: stitchSurface,
                border: Border(
                  top: BorderSide(
                    color: const Color(0xFFBEC8CE).withValues(alpha: 0.3),
                  ),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 16,
                    offset: const Offset(0, -4),
                  ),
                ],
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxPaperWidth),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Action Row 1: Cetak Thermal & Cetak PDF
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
                                  );
                                }
                              },
                              icon: const Icon(
                                Icons.bluetooth_connected,
                                size: 18,
                              ),
                              label: const Text(
                                'Cetak Thermal',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: headerAccentColor,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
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
                            child: ElevatedButton.icon(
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
                                );
                              },
                              icon: Icon(
                                Icons.picture_as_pdf,
                                size: 18,
                                color: headerAccentColor,
                              ),
                              label: const Text(
                                'Simpan PDF',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: headerBannerBg,
                                foregroundColor: headerAccentColor,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                                elevation: 0,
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
                        child: OutlinedButton.icon(
                          onPressed: () => Navigator.pop(context),
                          icon: Icon(
                            isPreviewOnly
                                ? Icons.check_circle_outline
                                : Icons.add_circle_outline,
                            size: 18,
                            color: stitchPrimary,
                          ),
                          label: Text(
                            isPreviewOnly
                                ? 'Tutup Pratinjau'
                                : 'Selesai & Transaksi Baru',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: stitchPrimary,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            backgroundColor: Colors.white,
                            side: const BorderSide(color: Color(0xFFCBD5E1)),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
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
            '*** PESANAN DAPUR ***',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w900,
              color: Color(0xFF1E1B4B),
              letterSpacing: 1.2,
              fontFamily: 'monospace',
            ),
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: 2),
        const Center(
          child: Text(
            '( KITCHEN ORDER TICKET )',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: Color(0xFF6B7280),
              letterSpacing: 0.8,
            ),
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: 8),

        // Prominent Table & Order Callout Box
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
          decoration: BoxDecoration(
            color: const Color(0xFFF3F4F6),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: const Color(0xFF1F2937), width: 1.5),
          ),
          child: Column(
            children: [
              const Text(
                'MEJA #04 — DINE IN',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF111827),
                  letterSpacing: 1.0,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 2),
              Text(
                'TIKET: ${transaction.invoiceNumber}',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF4B5563),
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
          transaction.cashierId?.isNotEmpty == true
              ? transaction.cashierId!
              : 'Budi Santoso',
          isMono: true,
        ),

        const ThermalDashedDivider(verticalPadding: 8),

        // Kitchen Items List (QTY & Notes prioritized, NO PRICES)
        ...transaction.items.map((item) {
          final note = _extractItemNote(item.productName);
          final cleanName = _extractCleanName(item.productName);
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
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
                        color: const Color(0xFF111827),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        '${item.quantity}x',
                        style: const TextStyle(
                          fontSize: 13,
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
                          color: Color(0xFF111827),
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
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: const Color(0xFFFECACA)),
                      ),
                      child: Text(
                        '👉 Note: $note',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFDC2626),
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
            color: const Color(0xFFF9FAFB),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: const Color(0xFFE5E7EB)),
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
                        color: const Color(0xFF374151),
                        width: 1.5,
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
                      color: Color(0xFF374151),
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
                    style: TextStyle(fontSize: 10, color: Color(0xFF6B7280)),
                  ),
                  Text(
                    '____________________',
                    style: TextStyle(fontSize: 10, color: Color(0xFF6B7280)),
                  ),
                ],
              ),
            ],
          ),
        ),

        const SizedBox(height: 10),
        const Center(
          child: Text(
            '*** HARAP SEGERA DIPROSES ***',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: Color(0xFF6B7280),
              letterSpacing: 1.0,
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
        // Store Icon & Profile
        Center(
          child: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: const Color(0xFFCA8A04).withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.receipt_long,
              color: Color(0xFFCA8A04),
              size: 20,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          settings.storeName.isNotEmpty
              ? settings.storeName.toUpperCase()
              : 'KOPRAS COFFEE & EATERY',
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: stitchTextDark,
            letterSpacing: 0.5,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 2),
        Text(
          settings.storeAddress.isNotEmpty
              ? settings.storeAddress
              : 'Jl. Sudirman No. 42, Senayan, Jakarta Selatan',
          style: const TextStyle(fontSize: 11, color: stitchTextMuted),
          textAlign: TextAlign.center,
        ),
        if (settings.storePhone.isNotEmpty) ...[
          const SizedBox(height: 1),
          Text(
            'Telp: ${settings.storePhone}',
            style: const TextStyle(fontSize: 11, color: stitchTextMuted),
            textAlign: TextAlign.center,
          ),
        ],

        const ThermalDashedDivider(verticalPadding: 8),

        // Tagihan Badge Title
        Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFFFEF9C3),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: const Color(0xFFFEF08A)),
            ),
            child: const Text(
              '=== STRUK TAGIHAN (BILL) ===',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: Color(0xFF854D0E),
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
          DateFormat(
            'dd MMM yyyy, HH:mm',
          ).format(transaction.createdAt.toLocal()),
          isMono: true,
        ),
        const SizedBox(height: 4),
        MockupReceiptRow(
          'Kasir',
          transaction.cashierId?.isNotEmpty == true
              ? transaction.cashierId!
              : 'Budi Santoso',
          isMono: true,
        ),
        const SizedBox(height: 4),
        const MockupReceiptRow(
          'Order Mode',
          'Meja #04 (Dine In)',
          isBold: true,
          isMono: true,
        ),
        const SizedBox(height: 4),
        const MockupReceiptRow(
          'Status',
          'BELUM LUNAS',
          isBold: true,
          isMono: true,
          valueColor: Color(0xFFCA8A04),
        ),

        const ThermalDashedDivider(verticalPadding: 8),

        // Items Breakdown
        ...transaction.items.map(
          (item) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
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
                          color: stitchTextDark,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      formatCurrency(item.subtotal),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: stitchTextDark,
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
                      color: stitchTextMuted,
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
            valueColor: const Color(0xFFEF4444),
          ),
        ],
        if (taxAmount > 0 || settings.taxEnabled) ...[
          const SizedBox(height: 4),
          MockupReceiptRow(
            '${settings.taxName.isNotEmpty ? settings.taxName : 'PPN'} (${settings.taxRate.toStringAsFixed(0)}%)',
            formatCurrency(taxAmount),
            isMono: true,
          ),
        ],

        const ThermalDashedDivider(verticalPadding: 8),

        // Total Tagihan Row
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'TOTAL TAGIHAN',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: stitchTextDark,
                letterSpacing: 0.8,
              ),
            ),
            Text(
              formatCurrency(transaction.totalAmount),
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w900,
                color: Color(0xFFCA8A04),
              ),
            ),
          ],
        ),

        const ThermalDashedDivider(verticalPadding: 8),

        // Payment Instruction Box
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: const Color(0xFFFEFCE8),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFFFEF08A)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.payment, size: 15, color: Color(0xFFCA8A04)),
                  SizedBox(width: 6),
                  Text(
                    'Instruksi Pembayaran',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF854D0E),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              const Text(
                'Silakan lakukan pembayaran di Kasir.',
                style: TextStyle(
                  fontSize: 11,
                  color: Color(0xFF713F12),
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (settings.bankName.isNotEmpty &&
                  settings.bankAccount.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  'Transfer Bank: ${settings.bankName} ${settings.bankAccount}',
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: Color(0xFF713F12),
                    fontFamily: 'monospace',
                  ),
                ),
                if (settings.bankAccountHolder.isNotEmpty)
                  Text(
                    'a.n. ${settings.bankAccountHolder}',
                    style: const TextStyle(
                      fontSize: 10,
                      color: Color(0xFF854D0E),
                    ),
                  ),
              ],
              const SizedBox(height: 4),
              const Text(
                'Menerima Tunai, QRIS, & Kartu Debit',
                style: TextStyle(fontSize: 10, color: Color(0xFF854D0E)),
              ),
              const SizedBox(height: 4),
              const Text(
                '* Struk ini BUKAN bukti pembayaran sah (Belum Lunas)',
                style: TextStyle(
                  fontSize: 9.5,
                  fontStyle: FontStyle.italic,
                  color: Color(0xFFCA8A04),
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
            color: Color(0xFF8A94A6),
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
        // Store Icon & Profile
        Center(
          child: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: const Color(0xFF16A34A).withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.coffee_rounded,
              color: Color(0xFF16A34A),
              size: 20,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          settings.storeName.isNotEmpty
              ? settings.storeName.toUpperCase()
              : 'KOPRAS COFFEE & EATERY',
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: stitchTextDark,
            letterSpacing: 0.5,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 2),
        Text(
          settings.storeAddress.isNotEmpty
              ? settings.storeAddress
              : 'Jl. Sudirman No. 42, Senayan, Jakarta Selatan',
          style: const TextStyle(fontSize: 11, color: stitchTextMuted),
          textAlign: TextAlign.center,
        ),
        if (settings.storePhone.isNotEmpty) ...[
          const SizedBox(height: 1),
          Text(
            'Telp: ${settings.storePhone}',
            style: const TextStyle(fontSize: 11, color: stitchTextMuted),
            textAlign: TextAlign.center,
          ),
        ],

        const ThermalDashedDivider(verticalPadding: 8),

        // Pembayaran Lunas Title
        Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFFDCFCE7),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: const Color(0xFFBBF7D0)),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.check_circle, size: 14, color: Color(0xFF16A34A)),
                SizedBox(width: 6),
                Text(
                  'STRUK PEMBAYARAN (LUNAS)',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF15803D),
                    letterSpacing: 0.8,
                    fontFamily: 'monospace',
                  ),
                ),
              ],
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
          DateFormat(
            'dd MMM yyyy, HH:mm',
          ).format(transaction.createdAt.toLocal()),
          isMono: true,
        ),
        const SizedBox(height: 4),
        MockupReceiptRow(
          'Kasir',
          transaction.cashierId?.isNotEmpty == true
              ? transaction.cashierId!
              : 'Budi Santoso',
          isMono: true,
        ),
        const SizedBox(height: 4),
        const MockupReceiptRow(
          'Order Mode',
          'Dine In #04',
          isBold: true,
          isMono: true,
        ),

        const ThermalDashedDivider(verticalPadding: 8),

        // Items Breakdown
        ...transaction.items.map(
          (item) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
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
                          color: stitchTextDark,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      formatCurrency(item.subtotal),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: stitchTextDark,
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
                      color: stitchTextMuted,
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
            valueColor: const Color(0xFFEF4444),
          ),
        ],
        if (taxAmount > 0 || settings.taxEnabled) ...[
          const SizedBox(height: 4),
          MockupReceiptRow(
            '${settings.taxName.isNotEmpty ? settings.taxName : 'PPN'} (${settings.taxRate.toStringAsFixed(0)}%)',
            formatCurrency(taxAmount),
            isMono: true,
          ),
        ],

        const ThermalDashedDivider(verticalPadding: 8),

        // TOTAL Row
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'TOTAL',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: stitchTextDark,
                letterSpacing: 0.8,
              ),
            ),
            Text(
              formatCurrency(transaction.totalAmount),
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: Color(0xFF16A34A),
              ),
            ),
          ],
        ),

        const ThermalDashedDivider(verticalPadding: 8),

        // Payment Info
        MockupReceiptRow(
          'Metode Pembayaran',
          method == 'Tunai' ? 'Tunai (Cash)' : method,
          isBold: true,
          isMono: true,
        ),
        if (method == 'Tunai' && receivedAmount != null) ...[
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
        if (method != 'Tunai') ...[
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: const Color(0xFFDCFCE7),
              borderRadius: BorderRadius.circular(6),
            ),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Status: LUNAS (Ref: QRIS-902382)',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF15803D),
                  ),
                ),
                Icon(Icons.verified, size: 14, color: Color(0xFF16A34A)),
              ],
            ),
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
            color: Color(0xFF8A94A6),
            height: 1.3,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 10),

        // Simulated QR Code
        ReceiptQrSimulator(
          receiptCode: 'kopras.pos/r/${transaction.invoiceNumber}',
        ),
        const SizedBox(height: 6),
        const Text(
          'Simpan struk untuk loyalty point',
          style: TextStyle(
            fontSize: 10,
            fontFamily: 'monospace',
            color: Color(0xFF8A94A6),
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  static String _extractItemNote(String name) {
    final match = RegExp(r'\((.*?)\)').firstMatch(name);
    if (match != null) {
      final note = match.group(1)?.trim() ?? '';
      if (note.isNotEmpty) return note;
    }
    if (name.contains('Kopi')) return 'Less Sugar, Extra Ice';
    if (name.contains('Nasi')) return 'Pedas Sedang, Telur Ceplok Matang';
    if (name.contains('Kentang')) return 'Saus Sambal Terpisah';
    return '';
  }

  static String _extractCleanName(String name) {
    return name.replaceAll(RegExp(r'\s*\(.*?\)'), '').trim();
  }
}
