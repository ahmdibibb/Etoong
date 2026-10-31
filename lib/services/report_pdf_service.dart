import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../utils/currency_formatter.dart';
import '../providers/report_provider.dart';
import '../providers/settings_provider.dart';
import '../config/app_constants.dart';
import '../utils/date_format.dart';

/// Service responsible for generating and exporting PDF reports.
/// Handles period label formatting, summary section, and transaction table.
class ReportPdfService {
  /// Generates and exports a PDF report for the given report data and settings.
  static Future<void> exportPdf({
    required ReportData report,
    required SettingsState settings,
    required ReportFilterState filter,
  }) async {
    final pdf = pw.Document();
    final dateFormat = AppDateFormat.dateTimeShort;

    // Determine period-specific labels and filename
    final periodInfo = _getPeriodInfo(filter);

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (ctx) => [
          // Header: title + store info
          pw.Header(
            level: 0,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  periodInfo.label,
                  style: pw.TextStyle(
                    fontSize: 20,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.SizedBox(height: 4),
                pw.Text(
                  settings.storeName.isNotEmpty ? settings.storeName : 'Etoong',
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

          // Period range + print timestamp
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'Periode: ${periodInfo.range}',
                style: pw.TextStyle(
                  fontSize: 11,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.Text(
                'Dicetak: ${DateFormat('dd MMM yyyy HH:mm').format(DateTime.now())}',
                style: const pw.TextStyle(fontSize: 10),
              ),
            ],
          ),
          pw.SizedBox(height: 20),

          // Summary box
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
                  'Rekap Kas',
                  style: pw.TextStyle(
                    fontSize: 14,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.SizedBox(height: 8),
                _pdfRow('Pendapatan', formatCurrency(report.totalSales)),
                _pdfRow('Pengeluaran', formatCurrency(report.totalExpenses)),
                _pdfRow(
                  'Sisa kas operasional',
                  formatCurrency(report.operatingResult),
                ),
                _pdfRow('Jumlah Transaksi', '${report.totalTransactions}'),
                pw.SizedBox(height: 8),
                pw.Text(
                  'Metode Pembayaran:',
                  style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                ),
                _pdfRow(
                  PaymentMethods.tunaiLabel,
                  '${report.cashCount} transaksi (${formatCurrency(report.cashTotal)})',
                ),
                _pdfRow(
                  'EDC',
                  '${report.edcCount} transaksi (${formatCurrency(report.edcTotal)})',
                ),
                _pdfRow(
                  'Transfer',
                  '${report.transferCount} transaksi (${formatCurrency(report.transferTotal)})',
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 20),

          if (report.expenses.isNotEmpty) ...[
            pw.Text(
              'Pengeluaran',
              style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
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
              cellHeight: 28,
              columnWidths: {
                0: const pw.FlexColumnWidth(2),
                1: const pw.FlexColumnWidth(3),
                2: const pw.FlexColumnWidth(2),
              },
              headers: ['Kategori', 'Catatan', 'Nominal'],
              data: report.expenses
                  .map(
                    (e) => [
                      e.categoryName ?? 'Lain-lain',
                      e.description ?? '-',
                      formatCurrency(e.amount),
                    ],
                  )
                  .toList(),
            ),
            pw.SizedBox(height: 20),
          ],

          // Product sales ranking table
          if (report.productSales.isNotEmpty) ...[
            pw.Text(
              'Produk Terlaris',
              style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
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
              cellHeight: 28,
              columnWidths: {
                0: const pw.FlexColumnWidth(0.5),
                1: const pw.FlexColumnWidth(3),
                2: const pw.FlexColumnWidth(1),
                3: const pw.FlexColumnWidth(2),
              },
              headers: ['#', 'Produk', 'Qty', 'Pendapatan'],
              data: report.productSales
                  .asMap()
                  .entries
                  .map(
                    (e) => [
                      '${e.key + 1}',
                      e.value.productName,
                      '${e.value.totalQuantity}',
                      formatCurrency(e.value.totalRevenue),
                    ],
                  )
                  .toList(),
            ),
            pw.SizedBox(height: 4),
            _pdfRow('Total Produk Keluar', '${report.totalProductsSold} pcs'),
            pw.SizedBox(height: 20),
          ],

          // Transaction detail table
          pw.Text(
            'Detail Transaksi',
            style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 8),
          if (report.transactions.isEmpty)
            pw.Center(
              child: pw.Text(
                'Tidak ada transaksi pada periode ini',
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
              cellHeight: 28,
              columnWidths: {
                0: const pw.FlexColumnWidth(2.5),
                1: const pw.FlexColumnWidth(2.5),
                2: const pw.FlexColumnWidth(1.5),
                3: const pw.FlexColumnWidth(2),
              },
              headers: ['Invoice', 'Tanggal', 'Metode', 'Total'],
              data: report.transactions
                  .map(
                    (tx) => [
                      tx.invoiceNumber,
                      dateFormat.format(tx.createdAt.toLocal()),
                      tx.paymentMethod,
                      formatCurrency(tx.totalAmount),
                    ],
                  )
                  .toList(),
            ),
        ],
      ),
    );

    await Printing.layoutPdf(
      name: periodInfo.fileName,
      onLayout: (format) async => pdf.save(),
    );
  }

  /// Helper: creates a label-value row in a PDF document.
  static pw.Widget _pdfRow(String label, String value) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label, style: const pw.TextStyle(fontSize: 10)),
          pw.Text(
            value,
            style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
          ),
        ],
      ),
    );
  }

  /// Returns period-specific label, range, and filename based on the filter.
  static _PeriodInfo _getPeriodInfo(ReportFilterState filter) {
    switch (filter.period) {
      case ReportPeriod.daily:
        return _PeriodInfo(
          label: 'Laporan & Rekap Kas Harian',
          range: AppDateFormat.dateLong.format(filter.endDate),
          fileName:
              'Laporan_Harian_${AppDateFormat.compactDate.format(filter.endDate)}',
        );
      case ReportPeriod.weekly:
        final start = filter.endDate.subtract(const Duration(days: 6));
        return _PeriodInfo(
          label: 'Laporan & Rekap Kas Mingguan',
          range:
              '${AppDateFormat.dateShort.format(start)} - ${AppDateFormat.dateShort.format(filter.endDate)}',
          fileName:
              'Laporan_Mingguan_${AppDateFormat.compactDate.format(start)}-${AppDateFormat.compactDate.format(filter.endDate)}',
        );
      case ReportPeriod.monthly:
        return _PeriodInfo(
          label: 'Laporan & Rekap Kas Bulanan',
          range: AppDateFormat.monthYear.format(filter.endDate),
          fileName:
              'Laporan_Bulanan_${DateFormat('yyyyMM').format(filter.endDate)}',
        );
      case ReportPeriod.custom:
        return _PeriodInfo(
          label: 'Laporan & Rekap Kas',
          range:
              '${AppDateFormat.dateShort.format(filter.startDate)} - ${AppDateFormat.dateShort.format(filter.endDate)}',
          fileName:
              'Laporan_${AppDateFormat.compactDate.format(filter.startDate)}_${AppDateFormat.compactDate.format(filter.endDate)}',
        );
    }
  }
}

/// Internal data class for period-related labels.
class _PeriodInfo {
  final String label;
  final String range;
  final String fileName;
  const _PeriodInfo({
    required this.label,
    required this.range,
    required this.fileName,
  });
}
