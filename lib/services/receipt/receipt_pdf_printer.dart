import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:intl/intl.dart';
import '../../utils/currency_formatter.dart';
import '../../models/transaction.dart';
import '../../providers/settings_provider.dart';
import '../../config/app_constants.dart';
import '../../utils/date_format.dart';

class ReceiptPdfPrinter {
  /// Builds a PDF document representation of the receipt for
  /// Pembayaran, Tagihan, or Dapur.
  static pw.Document buildReceiptDocument(
    Transaction transaction,
    SettingsState settings,
    String method,
    int subtotal,
    int taxAmount, {
    int? receivedAmount,
    int? changeAmount,
    bool isBill = false,
    String receiptType = 'Pembayaran',
    String? cashierName,
    String? orderName,
  }) {
    final pdf = pw.Document();

    final effectiveType = receiptType == 'Dapur'
        ? 'Dapur'
        : (isBill || receiptType == 'Tagihan' ? 'Tagihan' : 'Pembayaran');

    final resolvedCashier = _resolveCashier(transaction.cashierId, cashierName);
    // Nama pesanan kosong berarti baris nama tidak dicetak; 'Dine In' bukan
    // data transaksi ini.
    final String? resolvedOrder = orderName?.trim().isNotEmpty == true
        ? orderName!.trim()
        : null;

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.roll80,
        margin: const pw.EdgeInsets.all(12),
        build: (pw.Context context) {
          // ─── 1. STRUK DAPUR (KITCHEN TICKET) ───
          if (effectiveType == 'Dapur') {
            final totalCount = transaction.items.fold<int>(
              0,
              (sum, i) => sum + i.quantity,
            );
            return pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Center(
                  child: pw.Text(
                    'PESANAN DAPUR',
                    style: pw.TextStyle(
                      fontSize: 14,
                      fontWeight: pw.FontWeight.bold,
                      letterSpacing: 1.5,
                    ),
                  ),
                ),
                pw.Center(
                  child: pw.Text(
                    '( KITCHEN ORDER TICKET )',
                    style: const pw.TextStyle(
                      fontSize: 9,
                      color: PdfColors.grey700,
                    ),
                  ),
                ),
                pw.SizedBox(height: 8),
                if (resolvedOrder != null)
                  pw.Container(
                    width: double.infinity,
                    padding: const pw.EdgeInsets.symmetric(vertical: 6),
                    decoration: pw.BoxDecoration(
                      color: PdfColors.grey200,
                      borderRadius: pw.BorderRadius.circular(4),
                    ),
                    child: pw.Center(
                      child: pw.Text(
                        resolvedOrder.toUpperCase(),
                        style: pw.TextStyle(
                          fontSize: 12,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                pw.SizedBox(height: 8),
                pw.Divider(thickness: 1, borderStyle: pw.BorderStyle.dashed),
                pw.SizedBox(height: 4),

                _pdfRow('No. Pesanan', transaction.invoiceNumber, isBold: true),
                _pdfRow(
                  'Waktu Masuk',
                  DateFormat(
                    'dd MMM yyyy, HH:mm:ss',
                  ).format(transaction.createdAt.toLocal()),
                ),
                _pdfRow('Server / Kasir', resolvedCashier),

                pw.SizedBox(height: 4),
                pw.Divider(thickness: 1, borderStyle: pw.BorderStyle.dashed),
                pw.SizedBox(height: 8),

                // Items list without price
                ...transaction.items.map((item) {
                  final note = _getItemNote(item.productName);
                  return pw.Padding(
                    padding: const pw.EdgeInsets.only(bottom: 6),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Row(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Container(
                              padding: const pw.EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 1,
                              ),
                              decoration: pw.BoxDecoration(
                                color: PdfColors.black,
                                borderRadius: pw.BorderRadius.circular(2),
                              ),
                              child: pw.Text(
                                '${item.quantity}x',
                                style: pw.TextStyle(
                                  fontSize: 10,
                                  fontWeight: pw.FontWeight.bold,
                                  color: PdfColors.white,
                                ),
                              ),
                            ),
                            pw.SizedBox(width: 6),
                            pw.Expanded(
                              child: pw.Text(
                                item.productName.toUpperCase(),
                                style: pw.TextStyle(
                                  fontSize: 10,
                                  fontWeight: pw.FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (note.isNotEmpty) ...[
                          pw.SizedBox(height: 2),
                          pw.Padding(
                            padding: const pw.EdgeInsets.only(left: 20),
                            child: pw.Text(
                              '* Note: $note',
                              style: pw.TextStyle(
                                fontSize: 8.5,
                                fontStyle: pw.FontStyle.italic,
                                color: PdfColors.red800,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                }),

                pw.SizedBox(height: 4),
                pw.Divider(thickness: 1, borderStyle: pw.BorderStyle.dashed),
                pw.SizedBox(height: 6),
                _pdfRow('TOTAL ITEM', '$totalCount Item', isBold: true),
                pw.SizedBox(height: 4),
                pw.Divider(thickness: 1, borderStyle: pw.BorderStyle.dashed),
                pw.SizedBox(height: 12),
                pw.Center(
                  child: pw.Text(
                    '*** SELESAIKAN PESANAN ***',
                    style: pw.TextStyle(
                      fontSize: 10,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ),
                pw.SizedBox(height: 10),
              ],
            );
          }

          // ─── 2. STRUK TAGIHAN ATAU 3. STRUK PEMBAYARAN ───
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              // Header
              pw.Center(
                child: pw.Text(
                  settings.storeName.isNotEmpty
                      ? settings.storeName.toUpperCase()
                      : 'ETOONG POS',
                  style: pw.TextStyle(
                    fontSize: 12,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
              if (settings.storeAddress.isNotEmpty)
                pw.Center(
                  child: pw.Text(
                    settings.storeAddress,
                    style: const pw.TextStyle(
                      fontSize: 8.5,
                      color: PdfColors.grey700,
                    ),
                    textAlign: pw.TextAlign.center,
                  ),
                ),
              if (settings.storePhone.isNotEmpty)
                pw.Center(
                  child: pw.Text(
                    'Telp: ${settings.storePhone}',
                    style: const pw.TextStyle(
                      fontSize: 8.5,
                      color: PdfColors.grey700,
                    ),
                  ),
                ),

              pw.SizedBox(height: 8),
              pw.Divider(thickness: 1, borderStyle: pw.BorderStyle.dashed),
              pw.SizedBox(height: 6),

              pw.Center(
                child: pw.Text(
                  effectiveType == 'Tagihan'
                      ? 'BILL TAGIHAN'
                      : 'STRUK PEMBAYARAN',
                  style: pw.TextStyle(
                    fontSize: 11,
                    fontWeight: pw.FontWeight.bold,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
              pw.SizedBox(height: 6),

              // Info
              _pdfRow(
                'Metode Pembayaran',
                effectiveType == 'Tagihan' ? '-' : method,
                isBold: true,
              ),
              _pdfRow(
                effectiveType == 'Tagihan' ? 'No. Tagihan' : 'No. Pesanan',
                transaction.invoiceNumber,
                isBold: true,
              ),
              _pdfRow(
                effectiveType == 'Tagihan'
                    ? 'Tanggal Tagihan'
                    : 'Tanggal Bayar',
                AppDateFormat.dateTimeShort.format(
                  transaction.createdAt.toLocal(),
                ),
                isBold: true,
              ),
              _pdfRow('Kasir', resolvedCashier, isBold: true),

              pw.SizedBox(height: 4),
              pw.Divider(thickness: 1, borderStyle: pw.BorderStyle.dashed),
              pw.SizedBox(height: 6),

              // Items
              ...transaction.items.map(
                (item) => pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(vertical: 2.5),
                  child: pw.Row(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.SizedBox(
                        width: 25,
                        child: pw.Text(
                          '${item.quantity}x',
                          style: pw.TextStyle(
                            fontSize: 9,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                      ),
                      pw.Expanded(
                        child: pw.Text(
                          item.productName,
                          style: pw.TextStyle(
                            fontSize: 9,
                            fontWeight: pw.FontWeight.bold,
                          ),
                          maxLines: 2,
                        ),
                      ),
                      pw.SizedBox(width: 4),
                      pw.Text(
                        formatCurrency(item.subtotal),
                        style: pw.TextStyle(
                          fontSize: 9,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              pw.SizedBox(height: 4),
              pw.Divider(thickness: 1, borderStyle: pw.BorderStyle.dashed),
              pw.SizedBox(height: 6),

              // Subtotal & Tax
              _pdfRow('Subtotal', formatCurrency(subtotal), isBold: true),

              if (transaction.discountAmount > 0)
                _pdfRow(
                  'Diskon',
                  '- ${formatCurrency(transaction.discountAmount)}',
                  isBold: true,
                ),

              if (taxAmount > 0 || settings.taxEnabled)
                _pdfRow(
                  taxAmount > 0
                      ? 'Pajak (${settings.taxRate.toStringAsFixed(0)}%)'
                      : 'Pajak',
                  formatCurrency(taxAmount),
                ),

              pw.SizedBox(height: 4),
              pw.Divider(thickness: 1, borderStyle: pw.BorderStyle.dashed),
              pw.SizedBox(height: 6),

              // Total
              _pdfRow(
                effectiveType == 'Tagihan' ? 'TOTAL TAGIHAN' : 'TOTAL',
                formatCurrency(transaction.totalAmount),
                isBold: true,
              ),

              // Tagihan Payment info or Cash info
              if (effectiveType == 'Tagihan') ...[
                pw.SizedBox(height: 6),
                pw.Divider(thickness: 1, borderStyle: pw.BorderStyle.dashed),
                pw.SizedBox(height: 6),
                pw.Center(
                  child: pw.Text(
                    'Silakan bayar di kasir / transfer:',
                    style: const pw.TextStyle(
                      fontSize: 8.5,
                      color: PdfColors.grey800,
                    ),
                  ),
                ),
                if (settings.bankName.isNotEmpty &&
                    settings.bankAccount.isNotEmpty)
                  pw.Center(
                    child: pw.Text(
                      '${settings.bankName}: ${settings.bankAccount} (${settings.bankAccountHolder})',
                      style: pw.TextStyle(
                        fontSize: 8.5,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ),
              ] else if (PaymentMethods.isCash(method) &&
                  receivedAmount != null &&
                  changeAmount != null) ...[
                pw.SizedBox(height: 6),
                _pdfRow(
                  PaymentMethods.tunaiLabel,
                  formatCurrency(receivedAmount),
                ),
                _pdfRow('Kembalian', formatCurrency(changeAmount)),
              ],

              pw.SizedBox(height: 12),
              pw.Divider(thickness: 1, borderStyle: pw.BorderStyle.dashed),
              pw.SizedBox(height: 10),

              pw.Center(
                child: pw.Text(
                  effectiveType == 'Tagihan'
                      ? 'Mohon periksa pesanan Anda sebelum membayar.'
                      : (settings.receiptFooter.isNotEmpty
                            ? settings.receiptFooter
                            : 'Terima kasih atas pembelian Anda'),
                  style: const pw.TextStyle(
                    fontSize: 8.5,
                    color: PdfColors.grey800,
                  ),
                  textAlign: pw.TextAlign.center,
                ),
              ),
              pw.SizedBox(height: 10),
            ],
          );
        },
      ),
    );

    return pdf;
  }

  /// Sends receipt PDF to system print spooler.
  static Future<void> printPdf(
    Transaction transaction,
    SettingsState settings,
    String method,
    int subtotal,
    int taxAmount, {
    int? receivedAmount,
    int? changeAmount,
    bool isBill = false,
    String receiptType = 'Pembayaran',
    String? cashierName,
    String? orderName,
  }) async {
    final pdf = buildReceiptDocument(
      transaction,
      settings,
      method,
      subtotal,
      taxAmount,
      receivedAmount: receivedAmount,
      changeAmount: changeAmount,
      isBill: isBill,
      receiptType: receiptType,
      cashierName: cashierName,
      orderName: orderName,
    );

    final effectiveType = receiptType == 'Dapur'
        ? 'Dapur'
        : (isBill || receiptType == 'Tagihan' ? 'Tagihan' : 'Pembayaran');

    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => pdf.save(),
      name: '${effectiveType}_${transaction.invoiceNumber}',
    );
  }

  /// Shares receipt PDF via native share sheet.
  static Future<void> shareReceiptPdf(
    Transaction transaction,
    SettingsState settings,
    String method,
    int subtotal,
    int taxAmount, {
    int? receivedAmount,
    int? changeAmount,
    bool isBill = false,
    String receiptType = 'Pembayaran',
    String? cashierName,
    String? orderName,
  }) async {
    final pdf = buildReceiptDocument(
      transaction,
      settings,
      method,
      subtotal,
      taxAmount,
      receivedAmount: receivedAmount,
      changeAmount: changeAmount,
      isBill: isBill,
      receiptType: receiptType,
      cashierName: cashierName,
      orderName: orderName,
    );

    final bytes = await pdf.save();
    await Printing.sharePdf(
      bytes: bytes,
      filename: 'struk_${transaction.invoiceNumber}.pdf',
    );
  }

  static String _getItemNote(String name) {
    if (name.contains('Kopi')) return 'Less Sugar, Extra Ice';
    if (name.contains('Nasi')) return 'Pedas Sedang, Telur 1/2 matang';
    if (name.contains('Kentang')) return 'Saus sambal dipisah';
    return '';
  }

  /// Helper: creates a label-value row in a PDF document.
  static pw.Widget _pdfRow(String label, String value, {bool isBold = false}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 3),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            label,
            style: pw.TextStyle(
              fontSize: 9,
              color: PdfColors.grey700,
              fontWeight: isBold ? pw.FontWeight.bold : pw.FontWeight.normal,
            ),
          ),
          pw.Text(
            value,
            style: pw.TextStyle(
              fontSize: 9,
              color: PdfColors.black,
              fontWeight: isBold ? pw.FontWeight.bold : pw.FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }

  static String _resolveCashier(String? cashierId, String? cashierName) {
    if (cashierName != null && cashierName.trim().isNotEmpty) {
      return cashierName.trim();
    }
    if (cashierId == null || cashierId.trim().isEmpty) {
      return 'Kasir';
    }
    if (cashierId.contains('-') && cashierId.length >= 32) {
      return 'Kasir';
    }
    return cashierId.trim();
  }
}
