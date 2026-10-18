import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../../utils/currency_formatter.dart';
import '../../models/transaction.dart';
import '../../providers/settings_provider.dart';

class ReceiptPdfPrinter {
  /// Generates and prints a PDF receipt via the system print dialog.
  static Future<void> printPdf(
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
                  settings.storeName.isNotEmpty ? settings.storeName : 'Etoong',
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
                      fontSize: 9,
                      color: PdfColors.grey700,
                    ),
                    textAlign: pw.TextAlign.center,
                  ),
                ),
              if (settings.storePhone.isNotEmpty)
                pw.Center(
                  child: pw.Text(
                    settings.storePhone,
                    style: const pw.TextStyle(
                      fontSize: 9,
                      color: PdfColors.grey700,
                    ),
                  ),
                ),

              pw.SizedBox(height: 12),
              pw.Divider(
                thickness: 1,
                borderStyle: pw.BorderStyle.dashed,
                color: PdfColors.grey400,
              ),
              pw.SizedBox(height: 8),

              pw.Center(
                child: pw.Text(
                  isBill ? 'BILL TAGIHAN' : 'STRUK PEMBAYARAN',
                  style: pw.TextStyle(
                    fontSize: 12,
                    fontWeight: pw.FontWeight.bold,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
              pw.SizedBox(height: 8),

              // Info
              _pdfRow('Metode Pembayaran', isBill ? '-' : method, isBold: true),
              _pdfRow(
                'No. Pesanan',
                isBill ? '-' : transaction.invoiceNumber,
                isBold: true,
              ),
              _pdfRow(
                isBill ? 'Tanggal Tagihan' : 'Tanggal Bayar',
                DateFormat(
                  'dd MMM yyyy, HH:mm',
                ).format(transaction.createdAt.toLocal()),
                isBold: true,
              ),
              _pdfRow('Nama Kasir', 'Kasir', isBold: true),

              pw.SizedBox(height: 4),
              pw.Divider(
                thickness: 1,
                borderStyle: pw.BorderStyle.dashed,
                color: PdfColors.grey400,
              ),
              pw.SizedBox(height: 8),

              // Items
              ...transaction.items.map(
                (item) => pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(vertical: 3),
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
              pw.Divider(
                thickness: 1,
                borderStyle: pw.BorderStyle.dashed,
                color: PdfColors.grey400,
              ),
              pw.SizedBox(height: 8),

              // Subtotal & Tax
              _pdfRow('Subtotal', formatCurrency(subtotal), isBold: true),

              // Discount (Phase 3)
              if (transaction.discountAmount > 0)
                _pdfRow(
                  'Diskon',
                  '- ${formatCurrency(transaction.discountAmount)}',
                  isBold: true,
                ),

              // Tax
              _pdfRow(
                taxAmount > 0
                    ? 'Pajak (${settings.taxRate.toStringAsFixed(0)}%)'
                    : 'Pajak',
                formatCurrency(taxAmount),
              ),

              pw.SizedBox(height: 4),
              pw.Divider(
                thickness: 1,
                borderStyle: pw.BorderStyle.dashed,
                color: PdfColors.grey400,
              ),
              pw.SizedBox(height: 8),

              // Total
              _pdfRow(
                'Total',
                formatCurrency(transaction.totalAmount),
                isBold: true,
              ),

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
                color: PdfColors.grey400,
              ),
              pw.SizedBox(height: 16),

              pw.Center(
                child: pw.Text(
                  'Terima kasih atas pembelian Anda',
                  style: const pw.TextStyle(
                    fontSize: 9,
                    color: PdfColors.grey800,
                  ),
                ),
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
                  ),
                ),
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
  static pw.Widget _pdfRow(String label, String value, {bool isBold = false}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 4),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            label,
            style: pw.TextStyle(
              fontSize: 10,
              color: PdfColors.grey700,
              fontWeight: isBold ? pw.FontWeight.bold : pw.FontWeight.normal,
            ),
          ),
          pw.Text(
            value,
            style: pw.TextStyle(
              fontSize: 10,
              color: PdfColors.black,
              fontWeight: isBold ? pw.FontWeight.bold : pw.FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }
}
