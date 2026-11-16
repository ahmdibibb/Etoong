import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../features/cash_shift/models/shift_close_report.dart';
import '../utils/currency_formatter.dart';
import '../utils/date_format.dart';

/// PDF A4 laporan tutup kasir dan daftar barang/jasa terjual.
///
/// Angka selalu dari `close_report` beku (atau pratinjau yang memakai penyusun
/// server yang sama). Tidak ada perhitungan ulang di sisi aplikasi.
class ShiftCloseReportPdfService {
  ShiftCloseReportPdfService._();

  /// Bangun dokumen tanpa membuka dialog cetak (dipakai test & share).
  static Future<pw.Document> build(
    ShiftCloseReport report, {
    PostCloseCorrectionsView? corrections,
    bool includeItemsSold = true,
  }) async {
    final doc = pw.Document();
    final shift = report.shift;
    final cash = report.cash;

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (context) => [
          pw.Header(
            level: 0,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  (shift.storeName ?? '').isEmpty
                      ? 'ETOONG POS'
                      : shift.storeName!,
                  style: pw.TextStyle(
                    fontSize: 18,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                if ((shift.storeAddress ?? '').isNotEmpty)
                  pw.Text(
                    shift.storeAddress!,
                    style: const pw.TextStyle(fontSize: 9),
                  ),
                if ((shift.storePhone ?? '').isNotEmpty)
                  pw.Text(
                    'Telp: ${shift.storePhone}',
                    style: const pw.TextStyle(fontSize: 9),
                  ),
                pw.SizedBox(height: 6),
                pw.Text(
                  'Laporan Tutup Kasir · ${shift.shiftNumber}',
                  style: pw.TextStyle(
                    fontSize: 14,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          _metaTable(shift),
          pw.SizedBox(height: 12),
          _sectionTitle('Kas'),
          _kv('Modal awal', formatCurrency(cash.openingCash)),
          _kv('Penjualan tunai', formatCurrency(cash.cashSales)),
          _kv('Kas masuk', formatCurrency(cash.cashInTotal)),
          _kv('Kas keluar', formatCurrency(cash.cashOutTotal)),
          if (cash.priorShiftVoidCash > 0)
            _kv(
              'Pembatalan dari shift lain',
              formatCurrency(cash.priorShiftVoidCash),
            ),
          pw.Divider(),
          _kv('Kas seharusnya', formatCurrency(cash.expectedCash), bold: true),
          _kv('Kas dihitung', formatCurrency(cash.closingCash), bold: true),
          _kv(
            'Selisih',
            formatCurrency(cash.cashDifference),
            bold: true,
            color: cash.hasDifference ? PdfColors.red700 : PdfColors.green700,
          ),
          if (cash.hasDifference && (cash.differenceReason ?? '').isNotEmpty)
            _note('Alasan selisih: ${cash.differenceReason}'),
          if ((cash.closingNotes ?? '').isNotEmpty)
            _note('Catatan: ${cash.closingNotes}'),
          pw.SizedBox(height: 10),
          _sectionTitle('Pendapatan per metode'),
          for (final method in report.payments.methods)
            _kv('${method.method} (${method.count}x)', formatCurrency(method.gross)),
          _kv('Total pajak', formatCurrency(report.payments.totalTax)),
          pw.SizedBox(height: 10),
          _sectionTitle('Pengeluaran'),
          _kv('Dana laci', formatCurrency(report.expenses.drawerTotal)),
          _kv('Non-laci', formatCurrency(report.expenses.nonDrawerTotal)),
          for (final item in report.expenses.items)
            _sub(
              '${item.category ?? 'Tanpa kategori'}'
              '${(item.description ?? '').isEmpty ? '' : ' · ${item.description}'}',
              formatCurrency(item.amount),
            ),
          pw.SizedBox(height: 10),
          _sectionTitle('Kas masuk / keluar'),
          if (report.cashMovements.isEmpty)
            _note('Tidak ada kas masuk atau keluar pada shift ini.')
          else
            for (final movement in report.cashMovements)
              _sub(
                '${movement.isCashIn ? 'Masuk' : 'Keluar'}'
                '${(movement.reason ?? '').isEmpty ? '' : ' · ${movement.reason}'}',
                formatCurrency(movement.amount),
              ),
          pw.SizedBox(height: 10),
          _sectionTitle('Pembatalan'),
          _kv('Tunai dibatalkan', formatCurrency(report.voids.voidedCashTotal)),
          _kv('Dari shift lain', formatCurrency(report.voids.priorShiftVoidCash)),
          for (final item in report.voids.items)
            _sub(
              '${item.invoiceNumber}${item.carried ? ' (shift lain)' : ''}'
              '${(item.voidReason ?? '').isEmpty ? '' : ' · ${item.voidReason}'}',
              formatCurrency(item.totalAmount),
            ),
          if (includeItemsSold) ...[
            pw.SizedBox(height: 10),
            _sectionTitle('Barang & jasa terjual'),
            if (report.itemsSold.isEmpty)
              _note('Belum ada barang terjual pada shift ini.')
            else ...[
              for (final line in report.itemsSold.lines)
                _sub(
                  '${line.productName}${line.isService ? ' (jasa)' : ''}',
                  '${line.quantity}x · ${formatCurrency(line.subtotal)}',
                ),
              _kv(
                'Total ${report.itemsSold.totalQuantity} item',
                formatCurrency(report.itemsSold.totalSubtotal),
                bold: true,
              ),
            ],
          ],
          pw.SizedBox(height: 10),
          _kv(
            'Transaksi selesai',
            '${cash.transactionCount}',
            bold: true,
          ),
          _kv(
            'Pesanan tersimpan (${report.savedOrders.label})',
            '${report.savedOrders.syncedCount}',
          ),
          if (report.notes.isNotEmpty) ...[
            pw.SizedBox(height: 10),
            for (final note in report.notes) _note(note),
          ],
          if (corrections != null && !corrections.isEmpty) ...[
            pw.SizedBox(height: 10),
            pw.Divider(),
            _sectionTitle('Koreksi setelah tutup'),
            _note('Tidak mengubah laporan beku di atas.'),
            for (final item in corrections.items)
              _sub(
                '${item.typeLabel}'
                '${(item.reason ?? '').isEmpty ? '' : ' · ${item.reason}'}',
                formatCurrency(item.cashImpact),
              ),
            _kv(
              'Efek kas koreksi',
              formatCurrency(corrections.cashEffect),
              bold: true,
            ),
          ],
          pw.SizedBox(height: 16),
          pw.Text(
            'Dicetak ${AppDateFormat.dateTimeShortId.format(DateTime.now())}',
            style: const pw.TextStyle(fontSize: 8),
          ),
        ],
      ),
    );

    return doc;
  }

  /// Dialog cetak/simpan PDF sistem untuk laporan lengkap.
  static Future<void> export(
    ShiftCloseReport report, {
    PostCloseCorrectionsView? corrections,
  }) async {
    final doc = await build(report, corrections: corrections);
    await Printing.layoutPdf(
      onLayout: (format) async => doc.save(),
      name: 'Laporan_Tutup_Kasir_${report.shift.shiftNumber}',
    );
  }

  /// Dialog cetak/simpan PDF untuk daftar barang/jasa terjual saja.
  static Future<void> exportItemsSold(ShiftCloseReport report) async {
    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (context) => [
          pw.Header(
            level: 0,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  (report.shift.storeName ?? '').isEmpty
                      ? 'ETOONG POS'
                      : report.shift.storeName!,
                  style: pw.TextStyle(
                    fontSize: 16,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.Text(
                  'Barang & Jasa Terjual · Shift ${report.shift.shiftNumber}',
                  style: pw.TextStyle(
                    fontSize: 13,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          if (report.itemsSold.isEmpty)
            pw.Text('Belum ada barang terjual pada shift ini.')
          else
            pw.TableHelper.fromTextArray(
              headers: const ['Nama', 'Qty', 'Subtotal'],
              data: [
                for (final line in report.itemsSold.lines)
                  [
                    '${line.productName}${line.isService ? ' (jasa)' : ''}',
                    '${line.quantity}',
                    formatCurrency(line.subtotal),
                  ],
              ],
              headerStyle: pw.TextStyle(
                fontSize: 9,
                fontWeight: pw.FontWeight.bold,
              ),
              cellStyle: const pw.TextStyle(fontSize: 9),
              cellAlignments: {
                0: pw.Alignment.centerLeft,
                1: pw.Alignment.centerRight,
                2: pw.Alignment.centerRight,
              },
            ),
          pw.SizedBox(height: 10),
          pw.Text(
            'Total ${report.itemsSold.totalQuantity} item · '
            '${formatCurrency(report.itemsSold.totalSubtotal)}',
            style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
          ),
        ],
      ),
    );
    await Printing.layoutPdf(
      onLayout: (format) async => doc.save(),
      name: 'Barang_Terjual_${report.shift.shiftNumber}',
    );
  }

  static pw.Widget _metaTable(ShiftCloseHeader shift) {
    final rows = <List<String>>[
      ['Register', shift.registerName ?? '-'],
      ['Kasir', shift.openedByName ?? '-'],
      ['Ditutup oleh', shift.closedByName ?? '-'],
      if (shift.openedAt != null)
        ['Buka', AppDateFormat.dateTimeShortId.format(shift.openedAt!)],
      if (shift.closedAt != null)
        ['Tutup', AppDateFormat.dateTimeShortId.format(shift.closedAt!)],
    ];
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        for (final row in rows)
          pw.Row(
            children: [
              pw.SizedBox(
                width: 110,
                child: pw.Text(
                  row[0],
                  style: const pw.TextStyle(fontSize: 9),
                ),
              ),
              pw.Text(
                ': ${row[1]}',
                style: const pw.TextStyle(fontSize: 9),
              ),
            ],
          ),
      ],
    );
  }

  static pw.Widget _sectionTitle(String text) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 4),
      child: pw.Text(
        text,
        style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
      ),
    );
  }

  static pw.Widget _kv(
    String label,
    String value, {
    bool bold = false,
    PdfColor? color,
  }) {
    final style = pw.TextStyle(
      fontSize: 9,
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
      color: color,
    );
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label, style: style),
          pw.Text(value, style: style),
        ],
      ),
    );
  }

  static pw.Widget _sub(String label, String value) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(left: 12, top: 1, bottom: 1),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Expanded(
            child: pw.Text(
              label,
              style: const pw.TextStyle(fontSize: 8.5),
            ),
          ),
          pw.Text(value, style: const pw.TextStyle(fontSize: 8.5)),
        ],
      ),
    );
  }

  static pw.Widget _note(String text) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(top: 1, bottom: 1),
      child: pw.Text(
        text,
        style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
      ),
    );
  }
}
