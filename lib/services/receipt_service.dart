import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:blue_thermal_printer/blue_thermal_printer.dart';
import 'package:permission_handler/permission_handler.dart';
import '../config/app_theme.dart';
import '../models/transaction.dart';
import '../providers/settings_provider.dart';
import '../widgets/receipt_widgets.dart';
import '../utils/app_logger.dart';

/// Service responsible for all receipt operations:
/// - Showing the receipt preview dialog
/// - Generating PDF receipts for system printing
/// - Printing via Bluetooth thermal printer
class ReceiptService {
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
    final int subtotal =
        transaction.items.fold<int>(0, (sum, item) => sum + item.subtotal);
    final int taxAmount = transaction.totalAmount - subtotal;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        insetPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            // Header bar
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 16, 16, 16),
              child: Row(
                children: [
                  IconButton(
                    icon:
                        const Icon(Icons.arrow_back, color: Colors.black87),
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
                      vertical: 24, horizontal: 16),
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
                border:
                    Border(top: BorderSide(color: Colors.grey.shade200)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        printReceipt(
                          transaction,
                          settings,
                          method,
                          receivedAmount: receivedAmount,
                          changeAmount: changeAmount,
                          isBill: isBill,
                        );
                      },
                      style: OutlinedButton.styleFrom(
                        padding:
                            const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                        side: const BorderSide(color: AppTheme.primary),
                      ),
                      child: const Text('Cetak Struk',
                          style: TextStyle(
                              color: AppTheme.primary,
                              fontWeight: FontWeight.w600)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(ctx),
                      style: ElevatedButton.styleFrom(
                        padding:
                            const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                        backgroundColor: AppTheme.primary,
                        foregroundColor: Colors.white,
                      ),
                      child: const Text('Selesai',
                          style:
                              TextStyle(fontWeight: FontWeight.w600)),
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
          settings.storeName.isNotEmpty
              ? settings.storeName
              : 'Etoong',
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
                fontSize: 12, color: Colors.black54, height: 1.4),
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
        MockupReceiptRow(
            'Metode Pembayaran', isBill ? '-' : method),
        const SizedBox(height: 8),
        MockupReceiptRow('No. Pesanan',
            isBill ? '-' : transaction.invoiceNumber),
        const SizedBox(height: 8),
        MockupReceiptRow(
          isBill ? 'Tanggal Tagihan' : 'Tanggal Bayar',
          DateFormat('dd MMM yyyy, HH:mm')
              .format(transaction.createdAt.toLocal()),
        ),
        const SizedBox(height: 8),
        const MockupReceiptRow('Nama Kasir', 'Kasir'),

        const SizedBox(height: 16),
        const CustomDashedDivider(),
        const SizedBox(height: 16),

        // Items
        ...transaction.items.map((item) => Padding(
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
                          color: Colors.black87),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      item.productName,
                      style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Colors.black87,
                          height: 1.3),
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
                        color: Colors.black87),
                  ),
                ],
              ),
            )),

        const SizedBox(height: 4),
        const CustomDashedDivider(),
        const SizedBox(height: 16),

        // Subtotals
        MockupReceiptRow('Subtotal', formatCurrency(subtotal)),
        const SizedBox(height: 8),
        if (taxAmount > 0) ...[
          MockupReceiptRow(
            'Pajak (${settings.taxRate.toStringAsFixed(0)}%)',
            formatCurrency(taxAmount),
          ),
          const SizedBox(height: 8),
        ],

        const SizedBox(height: 8),
        const CustomDashedDivider(),
        const SizedBox(height: 16),

        // Grand total
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Total',
                style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Colors.black87)),
            Text(formatCurrency(transaction.totalAmount),
                style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Colors.black87)),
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

  /// Routes to Bluetooth or system PDF printing based on settings.
  static Future<void> printReceipt(
    Transaction transaction,
    SettingsState settings,
    String method, {
    int? receivedAmount,
    int? changeAmount,
    bool isBill = false,
  }) async {
    final int subtotal =
        transaction.items.fold<int>(0, (sum, item) => sum + item.subtotal);
    final int taxAmount = transaction.totalAmount - subtotal;

    // Route to Bluetooth if configured
    if (settings.printerMacAddress != null &&
        settings.printerMacAddress!.isNotEmpty) {
      await _printBluetooth(
        transaction, settings, method, subtotal, taxAmount,
        receivedAmount: receivedAmount,
        changeAmount: changeAmount,
        isBill: isBill,
      );
      return;
    }

    // Fallback: system PDF print dialog
    await _printPdf(
      transaction, settings, method, subtotal, taxAmount,
      receivedAmount: receivedAmount,
      changeAmount: changeAmount,
      isBill: isBill,
    );
  }

  /// Generates and prints a PDF receipt via the system print dialog.
  static Future<void> _printPdf(
    Transaction transaction,
    SettingsState settings,
    String method,
    int subtotal,
    int taxAmount, {
    int? receivedAmount,
    int? changeAmount,
    bool isBill = false,
  }) async {
    final pdf = pw.Document();

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.roll80,
        margin: const pw.EdgeInsets.all(12),
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              // Header
              pw.Center(
                child: pw.Text(
                  settings.storeName.isNotEmpty
                      ? settings.storeName
                      : 'Etoong',
                  style: pw.TextStyle(
                      fontSize: 12, fontWeight: pw.FontWeight.bold),
                ),
              ),
              if (settings.storeAddress.isNotEmpty)
                pw.Center(
                  child: pw.Text(settings.storeAddress,
                      style: const pw.TextStyle(
                          fontSize: 9, color: PdfColors.grey700),
                      textAlign: pw.TextAlign.center),
                ),
              if (settings.storePhone.isNotEmpty)
                pw.Center(
                  child: pw.Text(settings.storePhone,
                      style: const pw.TextStyle(
                          fontSize: 9, color: PdfColors.grey700)),
                ),

              pw.SizedBox(height: 12),
              pw.Divider(
                  thickness: 1,
                  borderStyle: pw.BorderStyle.dashed,
                  color: PdfColors.grey400),
              pw.SizedBox(height: 8),

              pw.Center(
                child: pw.Text(
                  isBill ? 'BILL TAGIHAN' : 'STRUK PEMBAYARAN',
                  style: pw.TextStyle(
                      fontSize: 12,
                      fontWeight: pw.FontWeight.bold,
                      letterSpacing: 1.2),
                ),
              ),
              pw.SizedBox(height: 8),

              // Info
              _pdfRow('Metode Pembayaran', isBill ? '-' : method,
                  isBold: true),
              _pdfRow('No. Pesanan',
                  isBill ? '-' : transaction.invoiceNumber,
                  isBold: true),
              _pdfRow(
                isBill ? 'Tanggal Tagihan' : 'Tanggal Bayar',
                DateFormat('dd MMM yyyy, HH:mm')
                    .format(transaction.createdAt.toLocal()),
                isBold: true,
              ),
              _pdfRow('Nama Kasir', 'Kasir', isBold: true),

              pw.SizedBox(height: 4),
              pw.Divider(
                  thickness: 1,
                  borderStyle: pw.BorderStyle.dashed,
                  color: PdfColors.grey400),
              pw.SizedBox(height: 8),

              // Items
              ...transaction.items.map((item) => pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(vertical: 3),
                    child: pw.Row(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.SizedBox(
                          width: 25,
                          child: pw.Text('${item.quantity}x',
                              style: pw.TextStyle(
                                  fontSize: 9,
                                  fontWeight: pw.FontWeight.bold)),
                        ),
                        pw.Expanded(
                          child: pw.Text(item.productName,
                              style: pw.TextStyle(
                                  fontSize: 9,
                                  fontWeight: pw.FontWeight.bold),
                              maxLines: 2),
                        ),
                        pw.SizedBox(width: 4),
                        pw.Text(formatCurrency(item.subtotal),
                            style: pw.TextStyle(
                                fontSize: 9,
                                fontWeight: pw.FontWeight.bold)),
                      ],
                    ),
                  )),

              pw.SizedBox(height: 4),
              pw.Divider(
                  thickness: 1,
                  borderStyle: pw.BorderStyle.dashed,
                  color: PdfColors.grey400),
              pw.SizedBox(height: 8),

              // Subtotal & Tax
              _pdfRow('Subtotal', formatCurrency(subtotal), isBold: true),
              if (taxAmount > 0)
                _pdfRow(
                    'Pajak (${settings.taxRate.toStringAsFixed(0)}%)',
                    formatCurrency(taxAmount),
                    isBold: true),

              pw.SizedBox(height: 4),
              pw.Divider(
                  thickness: 1,
                  borderStyle: pw.BorderStyle.dashed,
                  color: PdfColors.grey400),
              pw.SizedBox(height: 8),

              // Total
              _pdfRow('Total', formatCurrency(transaction.totalAmount),
                  isBold: true),

              if (!isBill &&
                  method == 'Tunai' &&
                  receivedAmount != null &&
                  changeAmount != null) ...[
                pw.SizedBox(height: 8),
                _pdfRow('Tunai', formatCurrency(receivedAmount)),
                _pdfRow('Kembalian', formatCurrency(changeAmount)),
              ],

              pw.SizedBox(height: 16),
              pw.Divider(
                  thickness: 1,
                  borderStyle: pw.BorderStyle.dashed,
                  color: PdfColors.grey400),
              pw.SizedBox(height: 16),

              pw.Center(
                child: pw.Text('Terima kasih atas pembelian Anda',
                    style: const pw.TextStyle(
                        fontSize: 9, color: PdfColors.grey800)),
              ),
              pw.SizedBox(height: 4),
              pw.Center(
                child: pw.Text(
                  settings.storeName.isNotEmpty ? settings.storeName : 'Etoong',
                  style: pw.TextStyle(
                      fontSize: 14,
                      fontWeight: pw.FontWeight.bold,
                      fontStyle: pw.FontStyle.italic,
                      color: PdfColors.orange,
                    )),
              ),
              pw.SizedBox(height: 12),
            ],
          );
        },
      ),
    );

    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => pdf.save(),
      name: 'Receipt_${transaction.invoiceNumber}',
    );
  }

  /// Helper: creates a label-value row in a PDF document.
  static pw.Widget _pdfRow(String label, String value,
      {bool isBold = false}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 4),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(label,
              style: pw.TextStyle(
                fontSize: 10,
                color: PdfColors.grey700,
                fontWeight:
                    isBold ? pw.FontWeight.bold : pw.FontWeight.normal,
              )),
          pw.Text(value,
              style: pw.TextStyle(
                fontSize: 10,
                color: PdfColors.black,
                fontWeight:
                    isBold ? pw.FontWeight.bold : pw.FontWeight.normal,
              )),
        ],
      ),
    );
  }

  /// Prints receipt via Bluetooth thermal printer.
  /// Handles permission requests, connection, and ESC/POS formatting.
  static Future<void> _printBluetooth(
    Transaction transaction,
    SettingsState settings,
    String method,
    int subtotal,
    int taxAmount, {
    int? receivedAmount,
    int? changeAmount,
    bool isBill = false,
  }) async {
    BlueThermalPrinter bluetooth = BlueThermalPrinter.instance;

    // Request required permissions
    await Permission.bluetooth.request();
    await Permission.bluetoothScan.request();
    await Permission.bluetoothConnect.request();
    await Permission.location.request();

    bool? isConnected = await bluetooth.isConnected;

    if (isConnected != true) {
      try {
        await bluetooth.connect(BluetoothDevice(
            settings.printerName ?? '', settings.printerMacAddress!));
      } catch (e) {
        AppLogger.error('Bluetooth connect failed: $e',
            tag: 'ReceiptService');
        return;
      }
    }

    String storeName = settings.storeName.isNotEmpty
        ? settings.storeName
        : 'Etoong';

    bluetooth.printCustom(storeName, 2, 1);
    if (settings.storeAddress.isNotEmpty) {
      bluetooth.printCustom(settings.storeAddress, 0, 1);
    }
    if (settings.storePhone.isNotEmpty) {
      bluetooth.printCustom(settings.storePhone, 0, 1);
    }

    bluetooth.printNewLine();
    bluetooth.printCustom("--------------------------------", 0, 1);
    bluetooth.printCustom(
        isBill ? 'BILL TAGIHAN' : 'STRUK PEMBAYARAN', 1, 1);
    bluetooth.printCustom("--------------------------------", 0, 1);
    bluetooth.printCustom(
        _pad('Metode Pembayaran', isBill ? '-' : method), 0, 0);
    bluetooth.printCustom(
        _pad('No. Pesanan', isBill ? '-' : transaction.invoiceNumber),
        0, 0);
    bluetooth.printCustom(
      _pad(
        isBill ? 'Tanggal Tagihan' : 'Tanggal Bayar',
        DateFormat('dd MMM yyyy, HH:mm')
            .format(transaction.createdAt.toLocal()),
      ),
      0, 0,
    );
    bluetooth.printCustom(_pad('Nama Kasir', 'Kasir'), 0, 0);

    bluetooth.printCustom("--------------------------------", 0, 1);

    for (var item in transaction.items) {
      // Format: quantity x name (wrap if needed)
      final itemLine = '${item.quantity}x ${item.productName}';
      final price = formatCurrency(item.subtotal);
      
      // If line is too long, print name on separate line
      if (itemLine.length + price.length > 30) {
        bluetooth.printCustom(itemLine, 0, 0);
        bluetooth.printCustom(_padRight(price), 0, 2); // Right align price
      } else {
        bluetooth.printCustom(_pad(itemLine, price), 0, 0);
      }
    }

    bluetooth.printCustom("--------------------------------", 0, 1);

    bluetooth.printCustom(
        _pad('Subtotal', formatCurrency(subtotal)), 1, 0);
    if (taxAmount > 0) {
      bluetooth.printCustom(
        _pad('Pajak (${settings.taxRate.toStringAsFixed(0)}%)',
            formatCurrency(taxAmount)),
        1, 0,
      );
    }

    bluetooth.printCustom("--------------------------------", 0, 1);

    bluetooth.printCustom(
        _pad('Total', formatCurrency(transaction.totalAmount)), 1, 0);

    if (!isBill &&
        method == 'Tunai' &&
        receivedAmount != null &&
        changeAmount != null) {
      bluetooth.printNewLine();
      bluetooth.printCustom(
          _pad('Tunai', formatCurrency(receivedAmount)), 0, 0);
      bluetooth.printCustom(
          _pad('Kembalian', formatCurrency(changeAmount)), 0, 0);
    }

    bluetooth.printNewLine();
    bluetooth.printCustom(
        "Terima kasih atas pembelian Anda", 0, 1);
    bluetooth.printCustom(storeName, 1, 1);
    bluetooth.printNewLine();
    bluetooth.printNewLine();
    bluetooth.paperCut();

    await bluetooth.disconnect();
  }

  /// Pads a left-right label pair to fill 32-char thermal printer width.
  static String _pad(String left, String right) {
    int space = 32 - left.length - right.length;
    if (space > 0) return left + (' ' * space) + right;
    return '$left $right';
  }

  /// Right-aligns text for 32-char thermal printer width.
  static String _padRight(String text) {
    int space = 32 - text.length;
    if (space > 0) return (' ' * space) + text;
    return text;
  }
}
