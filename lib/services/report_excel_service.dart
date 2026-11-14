import 'dart:io';

import 'package:excel/excel.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../config/app_constants.dart';
import '../models/financial_report.dart';
import '../models/transaction.dart';
import '../providers/report_provider.dart';
import '../providers/settings_provider.dart';
import '../utils/date_format.dart';
import '../utils/report_labels.dart';

/// Konteks cetak yang tidak ada di DTO: label periode, cabang, register,
/// shift, dan metode bayar.
class ReportExcelContext {
  const ReportExcelContext({
    required this.periodTitle,
    required this.periodRange,
    required this.storeLabel,
    this.registerLabel,
    this.shiftLabel,
    this.paymentMethodLabel,
    this.scopeLabel,
  });

  final String periodTitle;
  final String periodRange;
  final String storeLabel;
  final String? registerLabel;
  final String? shiftLabel;
  final String? paymentMethodLabel;
  final String? scopeLabel;

  /// Baris filter yang dicetak di header setiap sheet.
  List<String> get filterLines => [
    'Periode: $periodTitle · $periodRange',
    'Cakupan: ${scopeLabel ?? 'Cabang ini'}',
    'Cabang: $storeLabel',
    'Register: ${registerLabel ?? 'Semua register'}',
    'Shift: ${shiftLabel ?? 'Semua shift'}',
    'Metode bayar: ${paymentMethodLabel ?? 'Semua metode'}',
  ];

  factory ReportExcelContext.fromReport({
    required FinancialReport report,
    required ReportFilterState filter,
    required SettingsState settings,
  }) {
    final registerLabel = report.meta.registerId == null
        ? null
        : 'ID ${report.meta.registerId!.substring(0, 8)}';
    final shiftLabel = report.meta.shiftId == null
        ? null
        : 'ID ${report.meta.shiftId!.substring(0, 8)}';
    return ReportExcelContext(
      periodTitle: ReportLabels.periodTitle(filter),
      periodRange: ReportLabels.periodRange(filter),
      storeLabel: settings.storeName.isNotEmpty
          ? settings.storeName
          : report.meta.storeLabel,
      scopeLabel: report.meta.scope.label,
      registerLabel: registerLabel,
      shiftLabel: shiftLabel,
      paymentMethodLabel: report.meta.paymentMethod == null
          ? null
          : PaymentMethods.toUiLabel(report.meta.paymentMethod!),
    );
  }
}

/// Penyusun workbook `.xlsx` laporan keuangan.
///
/// Nominal ditulis sebagai [IntCellValue] dengan format `#,##0` dan tanggal
/// sebagai [DateCellValue], bukan teks, sehingga pembaca Excel bisa menjumlah
/// ulang dan memformat ulang tanpa kehilangan tipe. [buildWorkbook] murni
/// (tanpa I/O) agar bisa diuji dengan `Excel.decodeBytes`.
class ReportExcelBuilder {
  ReportExcelBuilder._();

  static const String sheetSummary = 'Ringkasan';
  static const String sheetDaily = 'Harian';
  static const String sheetPayment = 'Metode Bayar';
  static const String sheetProducts = 'Produk';
  static const String sheetExpenses = 'Pengeluaran';
  static const String sheetTransactions = 'Transaksi';
  static const String sheetReconciliation = 'Rekonsiliasi';

  static const List<String> sheetOrder = [
    sheetSummary,
    sheetDaily,
    sheetPayment,
    sheetProducts,
    sheetExpenses,
    sheetTransactions,
    sheetReconciliation,
  ];

  static final CellStyle _titleStyle = CellStyle(bold: true, fontSize: 14);
  static final CellStyle _metaStyle = CellStyle(fontSize: 10);
  static final CellStyle _headerStyle = CellStyle(
    bold: true,
    backgroundColorHex: ExcelColor.grey300,
    horizontalAlign: HorizontalAlign.Left,
    textWrapping: TextWrapping.WrapText,
  );
  static final CellStyle _sectionStyle = CellStyle(bold: true, fontSize: 11);
  static final CellStyle _moneyStyle = CellStyle(
    numberFormat: NumFormat.standard_3,
  );
  static final CellStyle _moneyBoldStyle = CellStyle(
    numberFormat: NumFormat.standard_3,
    bold: true,
  );
  static final CellStyle _dateStyle = CellStyle(
    numberFormat: NumFormat.standard_14,
  );
  static final CellStyle _integerStyle = CellStyle(
    numberFormat: NumFormat.standard_1,
  );
  static final CellStyle _integerBoldStyle = CellStyle(
    numberFormat: NumFormat.standard_1,
    bold: true,
  );
  static final CellStyle _noteStyle = CellStyle(
    fontSize: 9,
    italic: true,
    textWrapping: TextWrapping.WrapText,
  );

  /// Susun workbook lengkap; kembalikan byte `.xlsx`.
  static List<int> buildWorkbook({
    required FinancialReport report,
    required ReportExcelContext context,
    required SettingsState settings,
    List<Transaction> transactions = const [],
  }) {
    final excel = Excel.createExcel();

    _writeSummarySheet(excel, report, context);
    _writeDailySheet(excel, report, context);
    _writePaymentSheet(excel, report, context);
    _writeProductsSheet(excel, report, context);
    _writeExpensesSheet(excel, report, context);
    _writeTransactionsSheet(excel, report, context, transactions);
    _writeReconciliationSheet(excel, report, context);

    // Sheet bawaan paket bernama `Sheet1`. Paket menolak menghapus sheet
    // terakhir, jadi penghapusan harus terjadi setelah sheet laporan dibuat.
    if (excel.tables.containsKey('Sheet1')) {
      excel.delete('Sheet1');
    }

    excel.setDefaultSheet(sheetSummary);

    final bytes = excel.encode();
    if (bytes == null) {
      throw StateError('Workbook laporan gagal disusun');
    }
    return bytes;
  }

  // ── Ringkasan ───────────────────────────────────────────────────────────
  static void _writeSummarySheet(
    Excel excel,
    FinancialReport report,
    ReportExcelContext context,
  ) {
    final sheet = excel[sheetSummary];
    final totals = report.totals;

    _writeSheetHeader(sheet, context.periodTitle, context);

    sheet.appendRow([TextCellValue('Komponen'), TextCellValue('Nilai')]);
    final headerRow = sheet.maxRows - 1;
    for (var column = 0; column < 2; column++) {
      _styleCell(sheet, column, headerRow, _headerStyle);
    }

    void money(String label, int value, {bool bold = false}) {
      sheet.appendRow([TextCellValue(label), IntCellValue(value)]);
      _styleCell(
        sheet,
        1,
        sheet.maxRows - 1,
        bold ? _moneyBoldStyle : _moneyStyle,
      );
    }

    void number(String label, int value) {
      sheet.appendRow([TextCellValue(label), IntCellValue(value)]);
      _styleCell(sheet, 1, sheet.maxRows - 1, _integerStyle);
    }

    money('Penjualan bersih (tanpa pajak)', totals.netSales, bold: true);
    money('Diskon transaksi', totals.discounts);
    money('Pajak (kewajiban, bukan pendapatan)', totals.tax);
    money('Penerimaan bruto (termasuk pajak)', totals.grossReceipts);
    money('Penerimaan tunai', totals.cashReceipts);
    money('Penerimaan non-tunai', totals.nonCashReceipts);
    money('Pengeluaran operasional', totals.expenses);
    money('Hasil operasional', totals.operatingResult, bold: true);
    number('Jumlah transaksi', totals.transactionCount);
    money('Rata-rata per nota', totals.averageTicket);
    number('Transaksi void', totals.voidedCount);
    money('Nilai transaksi void', totals.voidedAmount);
    money('Subtotal produk', totals.productSubtotal);
    number('Jumlah produk terjual', totals.productQuantity);
    money('Perubahan kas fisik (ledger)', totals.cashLedgerNet);
    money('Kas awal shift', totals.openingCashTotal);

    sheet.appendRow([TextCellValue('')]);
    sheet.appendRow([
      TextCellValue('Status rekonsiliasi'),
      TextCellValue(
        report.reconciliation.balanced
            ? 'Seimbang'
            : 'Ada selisih — lihat sheet Rekonsiliasi',
      ),
    ]);

    if (report.meta.expensesScope == 'shift_filtered') {
      sheet.appendRow([
        TextCellValue('Catatan pengeluaran'),
        TextCellValue(
          'Filter register/shift memuat pengeluaran yang tercatat pada dimensi '
          'tersebut. Pengeluaran lama tanpa atribusi shift tidak ikut.',
        ),
      ]);
    }

    sheet.appendRow([
      TextCellValue(
        'Sisa kas tunai laporan = penjualan tunai − pengeluaran uang laci. '
        'Kas shift juga memperhitungkan modal awal dan kas masuk/keluar.',
      ),
    ]);
    _styleCell(sheet, 0, sheet.maxRows - 1, _noteStyle);

    sheet.setColumnWidth(0, 46);
    sheet.setColumnWidth(1, 24);
  }

  // ── Harian ──────────────────────────────────────────────────────────────
  static void _writeDailySheet(
    Excel excel,
    FinancialReport report,
    ReportExcelContext context,
  ) {
    final sheet = excel[sheetDaily];
    _writeSheetHeader(sheet, 'Rincian Harian', context);

    const headers = [
      'Tanggal',
      'Penjualan Bersih',
      'Pajak',
      'Penerimaan Bruto',
      'Pengeluaran',
      'Hasil Operasional',
      'Transaksi',
    ];
    sheet.appendRow(headers.map(TextCellValue.new).toList());
    final headerRow = sheet.maxRows - 1;
    for (var column = 0; column < headers.length; column++) {
      _styleCell(sheet, column, headerRow, _headerStyle);
    }

    for (final row in report.daily) {
      sheet.appendRow([
        DateCellValue.fromDateTime(row.date),
        IntCellValue(row.netSales),
        IntCellValue(row.tax),
        IntCellValue(row.gross),
        IntCellValue(row.expenses),
        IntCellValue(row.operatingResult),
        IntCellValue(row.transactionCount),
      ]);
      final excelRow = sheet.maxRows - 1;
      _styleCell(sheet, 0, excelRow, _dateStyle);
      for (var column = 1; column <= 5; column++) {
        _styleCell(sheet, column, excelRow, _moneyStyle);
      }
      _styleCell(sheet, 6, excelRow, _integerStyle);
    }

    // Baris total memakai total laporan, bukan penjumlahan ulang di sini.
    sheet.appendRow([
      TextCellValue('Total'),
      IntCellValue(report.totals.netSales),
      IntCellValue(report.totals.tax),
      IntCellValue(report.totals.grossReceipts),
      IntCellValue(report.totals.expenses),
      IntCellValue(report.totals.operatingResult),
      IntCellValue(report.totals.transactionCount),
    ]);
    final totalRow = sheet.maxRows - 1;
    _styleCell(sheet, 0, totalRow, _sectionStyle);
    for (var column = 1; column <= 5; column++) {
      _styleCell(sheet, column, totalRow, _moneyBoldStyle);
    }
    _styleCell(sheet, 6, totalRow, _integerBoldStyle);

    _setWidths(sheet, const [14, 18, 14, 18, 16, 20, 12]);
  }

  // ── Metode Bayar ────────────────────────────────────────────────────────
  static void _writePaymentSheet(
    Excel excel,
    FinancialReport report,
    ReportExcelContext context,
  ) {
    final sheet = excel[sheetPayment];
    _writeSheetHeader(sheet, 'Metode Pembayaran', context);

    const headers = [
      'Metode',
      'Transaksi',
      'Penjualan Bersih',
      'Pajak',
      'Penerimaan Bruto',
      'Kas Fisik',
    ];
    sheet.appendRow(headers.map(TextCellValue.new).toList());
    final headerRow = sheet.maxRows - 1;
    for (var column = 0; column < headers.length; column++) {
      _styleCell(sheet, column, headerRow, _headerStyle);
    }

    for (final row in report.paymentMethods) {
      sheet.appendRow([
        TextCellValue(PaymentMethods.toUiLabel(row.method)),
        IntCellValue(row.count),
        IntCellValue(row.netSales),
        IntCellValue(row.tax),
        IntCellValue(row.gross),
        IntCellValue(row.cashImpact),
      ]);
      final excelRow = sheet.maxRows - 1;
      _styleCell(sheet, 1, excelRow, _integerStyle);
      for (var column = 2; column <= 5; column++) {
        _styleCell(sheet, column, excelRow, _moneyStyle);
      }
    }

    sheet.appendRow([
      TextCellValue('Total'),
      IntCellValue(report.totals.transactionCount),
      IntCellValue(report.totals.netSales),
      IntCellValue(report.totals.tax),
      IntCellValue(report.totals.grossReceipts),
      IntCellValue(report.totals.cashReceipts),
    ]);
    final totalRow = sheet.maxRows - 1;
    _styleCell(sheet, 0, totalRow, _sectionStyle);
    for (var column = 1; column <= 5; column++) {
      _styleCell(sheet, column, totalRow, _moneyBoldStyle);
    }

    _setWidths(sheet, const [18, 12, 20, 14, 20, 16]);
  }

  // ── Produk ──────────────────────────────────────────────────────────────
  static void _writeProductsSheet(
    Excel excel,
    FinancialReport report,
    ReportExcelContext context,
  ) {
    final sheet = excel[sheetProducts];
    _writeSheetHeader(sheet, 'Produk Terjual', context);

    const headers = ['Peringkat', 'Produk', 'Jumlah Terjual', 'Subtotal Item'];
    sheet.appendRow(headers.map(TextCellValue.new).toList());
    final headerRow = sheet.maxRows - 1;
    for (var column = 0; column < headers.length; column++) {
      _styleCell(sheet, column, headerRow, _headerStyle);
    }

    for (var index = 0; index < report.products.length; index++) {
      final product = report.products[index];
      sheet.appendRow([
        IntCellValue(index + 1),
        TextCellValue(product.productName),
        IntCellValue(product.quantity),
        IntCellValue(product.revenue),
      ]);
      final excelRow = sheet.maxRows - 1;
      _styleCell(sheet, 0, excelRow, _integerStyle);
      _styleCell(sheet, 2, excelRow, _integerStyle);
      _styleCell(sheet, 3, excelRow, _moneyStyle);
    }

    sheet.appendRow([
      TextCellValue('Total'),
      TextCellValue(''),
      IntCellValue(report.totals.productQuantity),
      IntCellValue(report.totals.productSubtotal),
    ]);
    final totalRow = sheet.maxRows - 1;
    _styleCell(sheet, 0, totalRow, _sectionStyle);
    _styleCell(sheet, 2, totalRow, _integerBoldStyle);
    _styleCell(sheet, 3, totalRow, _moneyBoldStyle);

    _setWidths(sheet, const [12, 42, 16, 20]);
  }

  // ── Pengeluaran ─────────────────────────────────────────────────────────
  static void _writeExpensesSheet(
    Excel excel,
    FinancialReport report,
    ReportExcelContext context,
  ) {
    final sheet = excel[sheetExpenses];
    _writeSheetHeader(sheet, 'Pengeluaran Operasional', context);

    const headers = ['Tanggal', 'Kategori', 'Catatan', 'Nominal'];
    sheet.appendRow(headers.map(TextCellValue.new).toList());
    final headerRow = sheet.maxRows - 1;
    for (var column = 0; column < headers.length; column++) {
      _styleCell(sheet, column, headerRow, _headerStyle);
    }

    if (report.expenses.isEmpty) {
      sheet.appendRow([
        TextCellValue(
          report.meta.expensesIncluded
              ? 'Tidak ada pengeluaran pada periode ini'
              : 'Payload laporan tidak menyertakan pengeluaran',
        ),
      ]);
      _styleCell(sheet, 0, sheet.maxRows - 1, _noteStyle);
    }

    for (final expense in report.expenses) {
      sheet.appendRow([
        DateCellValue.fromDateTime(expense.date),
        TextCellValue(expense.displayCategory),
        TextCellValue(expense.description ?? ''),
        IntCellValue(expense.amount),
      ]);
      final excelRow = sheet.maxRows - 1;
      _styleCell(sheet, 0, excelRow, _dateStyle);
      _styleCell(sheet, 3, excelRow, _moneyStyle);
    }

    sheet.appendRow([
      TextCellValue('Total'),
      TextCellValue(''),
      TextCellValue(''),
      IntCellValue(report.totals.expenses),
    ]);
    final totalRow = sheet.maxRows - 1;
    _styleCell(sheet, 0, totalRow, _sectionStyle);
    _styleCell(sheet, 3, totalRow, _moneyBoldStyle);

    _setWidths(sheet, const [14, 26, 42, 18]);
  }

  // ── Transaksi ───────────────────────────────────────────────────────────
  static void _writeTransactionsSheet(
    Excel excel,
    FinancialReport report,
    ReportExcelContext context,
    List<Transaction> transactions,
  ) {
    final sheet = excel[sheetTransactions];
    _writeSheetHeader(sheet, 'Daftar Transaksi', context);

    const headers = [
      'Invoice',
      'Tanggal',
      'Metode',
      'Subtotal',
      'Diskon',
      'Pajak',
      'Total',
    ];
    sheet.appendRow(headers.map(TextCellValue.new).toList());
    final headerRow = sheet.maxRows - 1;
    for (var column = 0; column < headers.length; column++) {
      _styleCell(sheet, column, headerRow, _headerStyle);
    }

    if (transactions.isEmpty) {
      sheet.appendRow([
        TextCellValue(
          report.meta.scope == ReportScope.organization
              ? 'Daftar nota tidak ditampilkan pada cakupan semua cabang'
              : 'Tidak ada transaksi pada periode ini',
        ),
      ]);
      _styleCell(sheet, 0, sheet.maxRows - 1, _noteStyle);
    }

    for (final transaction in transactions) {
      sheet.appendRow([
        TextCellValue(transaction.invoiceNumber),
        DateCellValue.fromDateTime(transaction.createdAt.toLocal()),
        TextCellValue(PaymentMethods.toUiLabel(transaction.paymentMethod)),
        IntCellValue(transaction.resolvedSubtotal),
        IntCellValue(transaction.discountAmount),
        IntCellValue(transaction.resolvedTax),
        IntCellValue(transaction.totalAmount),
      ]);
      final excelRow = sheet.maxRows - 1;
      _styleCell(sheet, 1, excelRow, _dateStyle);
      for (var column = 3; column <= 6; column++) {
        _styleCell(sheet, column, excelRow, _moneyStyle);
      }
    }

    if (transactions.isNotEmpty) {
      sheet.appendRow([
        TextCellValue('Total laporan'),
        TextCellValue(''),
        TextCellValue(''),
        IntCellValue(report.totals.productSubtotal),
        IntCellValue(report.totals.discounts),
        IntCellValue(report.totals.tax),
        IntCellValue(report.totals.grossReceipts),
      ]);
      final totalRow = sheet.maxRows - 1;
      _styleCell(sheet, 0, totalRow, _sectionStyle);
      for (var column = 3; column <= 6; column++) {
        _styleCell(sheet, column, totalRow, _moneyBoldStyle);
      }
    }

    _setWidths(sheet, const [22, 14, 14, 16, 14, 14, 16]);
  }

  // ── Rekonsiliasi ────────────────────────────────────────────────────────
  static void _writeReconciliationSheet(
    Excel excel,
    FinancialReport report,
    ReportExcelContext context,
  ) {
    final sheet = excel[sheetReconciliation];
    _writeSheetHeader(sheet, 'Rekonsiliasi Ledger', context);

    const headers = [
      'Pemeriksaan',
      'Nilai Ledger',
      'Nilai Pembanding',
      'Selisih',
      'Status',
    ];
    sheet.appendRow(headers.map(TextCellValue.new).toList());
    final headerRow = sheet.maxRows - 1;
    for (var column = 0; column < headers.length; column++) {
      _styleCell(sheet, column, headerRow, _headerStyle);
    }

    for (final check in report.reconciliation.checks) {
      sheet.appendRow([
        TextCellValue(check.label),
        IntCellValue(check.ledger),
        IntCellValue(check.comparison),
        IntCellValue(check.difference),
        TextCellValue(check.matches ? 'Cocok' : 'Selisih'),
      ]);
      final excelRow = sheet.maxRows - 1;
      for (var column = 1; column <= 3; column++) {
        _styleCell(sheet, column, excelRow, _moneyStyle);
      }
    }

    sheet.appendRow([TextCellValue('')]);
    sheet.appendRow([
      TextCellValue('Kesimpulan'),
      TextCellValue(
        report.reconciliation.balanced
            ? 'Semua pemeriksaan cocok'
            : 'Ada selisih yang perlu dijelaskan',
      ),
    ]);
    sheet.appendRow([
      TextCellValue('Catatan pengeluaran'),
      TextCellValue(
        report.meta.expensesIncluded
            ? 'Semua pengeluaran mengurangi hasil operasional; hanya sumber '
                  'uang laci yang mengurangi sisa kas tunai.'
            : 'Payload laporan tidak menyertakan pengeluaran.',
      ),
    ]);
    sheet.appendRow([
      TextCellValue('Kas fisik'),
      TextCellValue(
        'Sisa kas tunai laporan dihitung dari penjualan tunai dikurangi '
        'pengeluaran uang laci.',
      ),
    ]);

    _setWidths(sheet, const [28, 18, 20, 14, 16]);
  }

  // ── Helper ──────────────────────────────────────────────────────────────
  static void _writeSheetHeader(
    Sheet sheet,
    String title,
    ReportExcelContext context,
  ) {
    sheet.appendRow([TextCellValue(title)]);
    _styleCell(sheet, 0, 0, _titleStyle);
    sheet.appendRow([TextCellValue(context.storeLabel)]);
    _styleCell(sheet, 0, sheet.maxRows - 1, _metaStyle);
    for (final line in context.filterLines) {
      sheet.appendRow([TextCellValue(line)]);
      _styleCell(sheet, 0, sheet.maxRows - 1, _metaStyle);
    }
    sheet.appendRow([
      TextCellValue(
        'Dibuat: ${AppDateFormat.dateTimeShortId.format(DateTime.now())}',
      ),
    ]);
    _styleCell(sheet, 0, sheet.maxRows - 1, _metaStyle);
    sheet.appendRow([TextCellValue('')]);
  }

  static void _styleCell(Sheet sheet, int column, int row, CellStyle style) {
    sheet
            .cell(
              CellIndex.indexByColumnRow(columnIndex: column, rowIndex: row),
            )
            .cellStyle =
        style;
  }

  static void _setWidths(Sheet sheet, List<double> widths) {
    for (var index = 0; index < widths.length; index++) {
      sheet.setColumnWidth(index, widths[index]);
    }
  }
}

/// Menyimpan workbook ke berkas sementara lalu membuka lembar berbagi.
class ReportExcelService {
  const ReportExcelService();

  static const String xlsxMimeType =
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

  /// Susun workbook dan bagikan sebagai lampiran `.xlsx`.
  Future<void> exportAndShare({
    required FinancialReport report,
    required ReportFilterState filter,
    required SettingsState settings,
    List<Transaction> transactions = const [],
  }) async {
    final context = ReportExcelContext.fromReport(
      report: report,
      filter: filter,
      settings: settings,
    );
    final bytes = ReportExcelBuilder.buildWorkbook(
      report: report,
      context: context,
      settings: settings,
      transactions: transactions,
    );

    final directory = await getTemporaryDirectory();
    final file = File(
      '${directory.path}${Platform.pathSeparator}'
      '${ReportLabels.fileStem(filter)}.xlsx',
    );
    await file.writeAsBytes(bytes, flush: true);

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: xlsxMimeType)],
        subject: 'Laporan Keuangan Etoong',
        title: 'Laporan Keuangan Etoong',
      ),
    );
  }
}
