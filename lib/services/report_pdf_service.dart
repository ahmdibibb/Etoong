import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../config/app_constants.dart';
import '../models/financial_report.dart';
import '../models/transaction.dart';
import '../providers/report_provider.dart';
import '../providers/settings_provider.dart';
import '../utils/currency_formatter.dart';
import '../utils/date_format.dart';
import '../utils/report_labels.dart';

/// Generator PDF laporan.
///
/// Semua nominal berasal dari [FinancialReport] — DTO yang sama dengan layar
/// Laporan dan Excel — sehingga PDF tidak pernah menghitung ulang angka.
class ReportPdfService {
  static Future<void> exportPdf({
    required FinancialReport report,
    required SettingsState settings,
    required ReportFilterState filter,
    List<Transaction> transactions = const [],
  }) async {
    final pdf = pw.Document();
    final title = ReportLabels.periodTitle(filter);
    final range = ReportLabels.periodRange(filter);

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (ctx) => [
          pw.Header(
            level: 0,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  title,
                  style: pw.TextStyle(
                    fontSize: 20,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.SizedBox(height: 4),
                pw.Text(
                  settings.storeName.isNotEmpty
                      ? settings.storeName
                      : report.meta.storeLabel,
                  style: pw.TextStyle(
                    fontSize: 16,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                if (settings.storeAddress.isNotEmpty)
                  pw.Text(
                    settings.storeAddress,
                    style: const pw.TextStyle(fontSize: 10),
                  ),
                if (settings.storePhone.isNotEmpty)
                  pw.Text(
                    'Telp: ${settings.storePhone}',
                    style: const pw.TextStyle(fontSize: 10),
                  ),
              ],
            ),
          ),
          pw.SizedBox(height: 8),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'Periode: $range',
                style: pw.TextStyle(
                  fontSize: 11,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.Text(
                'Dicetak: '
                '${AppDateFormat.dateTimeShortId.format(DateTime.now())}',
                style: const pw.TextStyle(fontSize: 10),
              ),
            ],
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            _scopeLine(report),
            style: const pw.TextStyle(fontSize: 10),
          ),
          pw.SizedBox(height: 16),

          // ── Ringkasan ──
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(),
              borderRadius: pw.BorderRadius.circular(8),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'Ringkasan',
                  style: pw.TextStyle(
                    fontSize: 14,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.SizedBox(height: 8),
                _pdfRow(
                  'Penjualan bersih (tanpa pajak)',
                  formatCurrency(report.totals.netSales),
                ),
                _pdfRow(
                  'Diskon transaksi',
                  formatCurrency(report.totals.discounts),
                ),
                _pdfRow(
                  'Pajak (kewajiban, bukan pendapatan)',
                  formatCurrency(report.totals.tax),
                ),
                _pdfRow(
                  'Penerimaan bruto (termasuk pajak)',
                  formatCurrency(report.totals.grossReceipts),
                ),
                _pdfRow(
                  'Penerimaan tunai',
                  formatCurrency(report.totals.cashReceipts),
                ),
                _pdfRow(
                  'Penerimaan non-tunai',
                  formatCurrency(report.totals.nonCashReceipts),
                ),
                _pdfRow(
                  'Pengeluaran operasional',
                  formatCurrency(report.totals.expenses),
                ),
                _pdfRow(
                  'Hasil operasional',
                  formatCurrency(report.totals.operatingResult),
                ),
                _pdfRow(
                  'Jumlah transaksi',
                  '${report.totals.transactionCount}',
                ),
                _pdfRow(
                  'Rata-rata per nota',
                  formatCurrency(report.totals.averageTicket),
                ),
                if (report.totals.voidedCount > 0)
                  _pdfRow(
                    'Transaksi void',
                    '${report.totals.voidedCount} '
                        '(${formatCurrency(report.totals.voidedAmount)})',
                  ),
                pw.SizedBox(height: 8),
                pw.Text(
                  'Metode Pembayaran:',
                  style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                ),
                for (final row in _paymentRows(report))
                  _pdfRow(
                    PaymentMethods.toUiLabel(row.method),
                    '${row.count} transaksi '
                        '(${formatCurrency(row.gross)})',
                  ),
              ],
            ),
          ),

          if (!report.meta.expensesIncluded) ...[
            pw.SizedBox(height: 10),
            pw.Text(
              'Catatan: filter register/shift aktif sehingga pengeluaran tidak '
              'dihitung. Pengeluaran tidak memiliki register/shift.',
              style: const pw.TextStyle(fontSize: 9),
            ),
          ],

          if (!report.reconciliation.balanced) ...[
            pw.SizedBox(height: 10),
            pw.Container(
              padding: const pw.EdgeInsets.all(8),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.orange700),
                borderRadius: pw.BorderRadius.circular(6),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'Rekonsiliasi: ada selisih',
                    style: pw.TextStyle(
                      fontSize: 10,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  for (final check in report.reconciliation.failingChecks)
                    pw.Text(
                      '${check.label}: ledger '
                      '${formatCurrency(check.ledger)}, pembanding '
                      '${formatCurrency(check.comparison)}, selisih '
                      '${formatCurrency(check.difference)}',
                      style: const pw.TextStyle(fontSize: 9),
                    ),
                ],
              ),
            ),
          ],

          pw.SizedBox(height: 18),

          if (report.daily.length > 1) ...[
            pw.Text(
              'Rincian Harian',
              style: pw.TextStyle(
                fontSize: 14,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.SizedBox(height: 8),
            pw.TableHelper.fromTextArray(
              headerStyle: pw.TextStyle(
                fontWeight: pw.FontWeight.bold,
                fontSize: 9,
              ),
              cellStyle: const pw.TextStyle(fontSize: 8),
              headerDecoration: const pw.BoxDecoration(
                color: PdfColors.grey300,
              ),
              cellHeight: 22,
              columnWidths: {
                0: const pw.FlexColumnWidth(2),
                1: const pw.FlexColumnWidth(2),
                2: const pw.FlexColumnWidth(2),
                3: const pw.FlexColumnWidth(2),
                4: const pw.FlexColumnWidth(1.2),
              },
              headers: ['Tanggal', 'Penjualan Bersih', 'Pajak', 'Pengeluaran', 'Transaksi'],
              data: report.daily
                  .map(
                    (row) => [
                      AppDateFormat.dateShortId.format(row.date),
                      formatCurrency(row.netSales),
                      formatCurrency(row.tax),
                      formatCurrency(row.expenses),
                      '${row.transactionCount}',
                    ],
                  )
                  .toList(),
            ),
            pw.SizedBox(height: 18),
          ],

          if (report.expenses.isNotEmpty) ...[
            pw.Text(
              'Pengeluaran',
              style: pw.TextStyle(
                fontSize: 14,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.SizedBox(height: 8),
            pw.TableHelper.fromTextArray(
              headerStyle: pw.TextStyle(
                fontWeight: pw.FontWeight.bold,
                fontSize: 9,
              ),
              cellStyle: const pw.TextStyle(fontSize: 8),
              headerDecoration: const pw.BoxDecoration(
                color: PdfColors.grey300,
              ),
              cellHeight: 24,
              columnWidths: {
                0: const pw.FlexColumnWidth(2),
                1: const pw.FlexColumnWidth(3),
                2: const pw.FlexColumnWidth(2),
              },
              headers: ['Kategori', 'Catatan', 'Nominal'],
              data: report.expenses
                  .map(
                    (expense) => [
                      expense.displayCategory,
                      expense.description ?? '-',
                      formatCurrency(expense.amount),
                    ],
                  )
                  .toList(),
            ),
            pw.SizedBox(height: 18),
          ],

          if (report.products.isNotEmpty) ...[
            pw.Text(
              'Produk Terlaris',
              style: pw.TextStyle(
                fontSize: 14,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.SizedBox(height: 8),
            pw.TableHelper.fromTextArray(
              headerStyle: pw.TextStyle(
                fontWeight: pw.FontWeight.bold,
                fontSize: 9,
              ),
              cellStyle: const pw.TextStyle(fontSize: 8),
              headerDecoration: const pw.BoxDecoration(
                color: PdfColors.grey300,
              ),
              cellHeight: 24,
              columnWidths: {
                0: const pw.FlexColumnWidth(0.5),
                1: const pw.FlexColumnWidth(3),
                2: const pw.FlexColumnWidth(1),
                3: const pw.FlexColumnWidth(2),
              },
              headers: ['#', 'Produk', 'Qty', 'Subtotal Item'],
              data: report.products.asMap().entries
                  .map(
                    (entry) => [
                      '${entry.key + 1}',
                      entry.value.productName,
                      '${entry.value.quantity}',
                      formatCurrency(entry.value.revenue),
                    ],
                  )
                  .toList(),
            ),
            pw.SizedBox(height: 4),
            _pdfRow(
              'Total produk keluar',
              '${report.totals.productQuantity} item',
            ),
            pw.SizedBox(height: 18),
          ],

          pw.Text(
            'Detail Transaksi',
            style: pw.TextStyle(
              fontSize: 14,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
          pw.SizedBox(height: 8),
          if (transactions.isEmpty)
            pw.Center(
              child: pw.Text(
                report.meta.scope == ReportScope.organization
                    ? 'Daftar nota tidak ditampilkan pada cakupan semua cabang'
                    : 'Tidak ada transaksi pada periode ini',
                style: const pw.TextStyle(fontSize: 10),
              ),
            )
          else
            pw.TableHelper.fromTextArray(
              headerStyle: pw.TextStyle(
                fontWeight: pw.FontWeight.bold,
                fontSize: 9,
              ),
              cellStyle: const pw.TextStyle(fontSize: 8),
              headerDecoration: const pw.BoxDecoration(
                color: PdfColors.grey300,
              ),
              cellHeight: 24,
              columnWidths: {
                0: const pw.FlexColumnWidth(2.5),
                1: const pw.FlexColumnWidth(2.5),
                2: const pw.FlexColumnWidth(1.5),
                3: const pw.FlexColumnWidth(2),
              },
              headers: ['Invoice', 'Tanggal', 'Metode', 'Total'],
              data: transactions
                  .map(
                    (tx) => [
                      tx.invoiceNumber,
                      AppDateFormat.dateTimeShortId.format(
                        tx.createdAt.toLocal(),
                      ),
                      PaymentMethods.toUiLabel(tx.paymentMethod),
                      formatCurrency(tx.totalAmount),
                    ],
                  )
                  .toList(),
            ),
        ],
      ),
    );

    await Printing.layoutPdf(
      name: ReportLabels.fileStem(filter),
      onLayout: (format) async => pdf.save(),
    );
  }

  static String _scopeLine(FinancialReport report) {
    final parts = <String>['Cabang: ${report.meta.storeLabel}'];
    if (report.meta.registerId != null) parts.add('Filter register aktif');
    if (report.meta.shiftId != null) parts.add('Filter shift aktif');
    if (report.meta.paymentMethod != null) {
      parts.add(
        'Metode: ${PaymentMethods.toUiLabel(report.meta.paymentMethod!)}',
      );
    }
    return parts.join(' · ');
  }

  /// Tiga metode baku selalu tercetak supaya pembaca tidak mengira metode yang
  /// tidak muncul berarti hilang dari laporan.
  static List<FinancialPaymentMethodRow> _paymentRows(FinancialReport report) {
    const canonical = [
      PaymentMethods.cashDb,
      PaymentMethods.edcDb,
      PaymentMethods.transferDb,
    ];
    final rows = <FinancialPaymentMethodRow>[];
    final used = <String>{};
    for (final method in canonical) {
      rows.add(report.paymentMethod(method));
      used.add(method.toLowerCase());
    }
    for (final row in report.paymentMethods) {
      final key = row.method.toLowerCase();
      if (row.method.trim().isEmpty || used.contains(key)) continue;
      rows.add(row);
      used.add(key);
    }
    return rows;
  }

  static pw.Widget _pdfRow(String label, String value) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Expanded(
            child: pw.Text(label, style: const pw.TextStyle(fontSize: 10)),
          ),
          pw.SizedBox(width: 8),
          pw.Text(
            value,
            style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
          ),
        ],
      ),
    );
  }
}
