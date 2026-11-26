import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:etoong/models/financial_report.dart';
import 'package:etoong/models/transaction.dart';
import 'package:etoong/models/transaction_item.dart';
import 'package:etoong/providers/report_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/services/report_excel_service.dart';

/// Workbook harus bisa dibaca kembali oleh pembaca `.xlsx` sungguhan.
/// Tes ini men-decode byte hasil [ReportExcelBuilder.buildWorkbook] dengan
/// `Excel.decodeBytes`, jadi yang diuji adalah berkas nyata — bukan string
/// yang kebetulan mirip.
FinancialReport _report() {
  return FinancialReport(
    meta: FinancialReportMeta(
      startDate: DateTime(2026, 11, 1),
      endDate: DateTime(2026, 11, 3),
      timezone: 'Asia/Jakarta',
      scope: ReportScope.store,
      storeIds: const ['st1'],
      storeNames: const ['Cabang Utama'],
      registerId: null,
      shiftId: null,
      paymentMethod: null,
      expensesIncluded: true,
      days: 3,
      generatedAt: DateTime(2026, 11, 3, 10),
    ),
    totals: const FinancialReportTotals(
      netSales: 300000,
      discounts: 15000,
      tax: 33000,
      grossReceipts: 333000,
      cashReceipts: 200000,
      nonCashReceipts: 133000,
      expenses: 50000,
      operatingResult: 250000,
      transactionCount: 4,
      averageTicket: 75000,
      voidedCount: 1,
      voidedAmount: 25000,
      productSubtotal: 315000,
      productQuantity: 9,
      cashLedgerNet: 200000,
      openingCashTotal: 100000,
    ),
    paymentMethods: const [
      FinancialPaymentMethodRow(
        method: 'Cash',
        count: 2,
        netSales: 180000,
        tax: 19800,
        gross: 199800,
        cashImpact: 199800,
      ),
      FinancialPaymentMethodRow(
        method: 'Transfer',
        count: 2,
        netSales: 120000,
        tax: 13200,
        gross: 133200,
        cashImpact: 0,
      ),
    ],
    daily: [
      FinancialDailyRow(
        date: DateTime(2026, 11, 1),
        netSales: 100000,
        tax: 11000,
        gross: 111000,
        expenses: 20000,
        operatingResult: 80000,
        transactionCount: 2,
      ),
      FinancialDailyRow(
        date: DateTime(2026, 11, 2),
        netSales: 0,
        tax: 0,
        gross: 0,
        expenses: 0,
        operatingResult: 0,
        transactionCount: 0,
      ),
      FinancialDailyRow(
        date: DateTime(2026, 11, 3),
        netSales: 200000,
        tax: 22000,
        gross: 222000,
        expenses: 30000,
        operatingResult: 170000,
        transactionCount: 2,
      ),
    ],
    products: const [
      FinancialProductRow(
        productName: 'Kopi Susu',
        quantity: 6,
        revenue: 108000,
      ),
      FinancialProductRow(
        productName: 'Croissant',
        quantity: 3,
        revenue: 75000,
      ),
    ],
    expenses: [
      FinancialExpenseRow(
        id: 'ex1',
        date: DateTime(2026, 11, 1),
        categoryName: 'Bahan Baku',
        categoryIcon: '📦',
        description: 'Susu UHT',
        amount: 20000,
      ),
      FinancialExpenseRow(
        id: 'ex2',
        date: DateTime(2026, 11, 3),
        categoryName: 'Listrik',
        amount: 30000,
      ),
    ],
    reconciliation: const FinancialReconciliation(
      balanced: false,
      checks: [
        FinancialReconciliationCheck(
          name: 'net_sales',
          ledger: 300000,
          source: 300000,
          matches: true,
        ),
        FinancialReconciliationCheck(
          name: 'tax',
          ledger: 33000,
          source: 30000,
          difference: 3000,
          matches: false,
        ),
      ],
    ),
  );
}

List<Transaction> _transactions() => [
  Transaction(
    id: 'tx1',
    invoiceNumber: 'INV-20261101-001',
    totalAmount: 111000,
    discountAmount: 5000,
    paymentMethod: 'Tunai',
    createdAt: DateTime(2026, 11, 1, 9, 30),
    items: [
      TransactionItem(
        id: 'ti1',
        transactionId: 'tx1',
        productId: 'p1',
        productName: 'Kopi Susu',
        productPrice: 18000,
        quantity: 6,
        subtotal: 108000,
      ),
    ],
  ),
  Transaction(
    id: 'tx2',
    invoiceNumber: 'INV-20261103-002',
    totalAmount: 222000,
    paymentMethod: 'Transfer',
    createdAt: DateTime(2026, 11, 3, 10, 15),
    items: [
      TransactionItem(
        id: 'ti2',
        transactionId: 'tx2',
        productId: 'p1',
        productName: 'Kopi Susu',
        productPrice: 18000,
        quantity: 3,
        subtotal: 75000,
      ),
    ],
  ),
];

ReportExcelContext _context() => const ReportExcelContext(
  periodTitle: 'Laporan Keuangan',
  periodRange: '01 Nov 2026 - 03 Nov 2026',
  storeLabel: 'Cabang Utama',
  scopeLabel: 'Cabang ini',
);

List<int> _build() => ReportExcelBuilder.buildWorkbook(
  report: _report(),
  context: _context(),
  settings: SettingsState.initial(),
  transactions: _transactions(),
);

Excel _decode(List<int> bytes) => Excel.decodeBytes(bytes);

/// Cari baris yang kolom pertamanya sama dengan [label].
List<Data?>? _rowWithLabel(Sheet sheet, String label) {
  for (final row in sheet.rows) {
    if (row.isEmpty) continue;
    final first = row.first?.value;
    if (first is TextCellValue && first.value.text == label) return row;
  }
  return null;
}

/// Nilai numerik pada sel, tanpa peduli tipe selnya.
int? _intAt(List<Data?> row, int column) {
  final value = row[column]?.value;
  if (value is IntCellValue) return value.value;
  if (value is DoubleCellValue) return value.value.round();
  return null;
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID', null);
  });

  group('ReportExcelBuilder.buildWorkbook', () {
    test('menghasilkan 7 sheet dengan nama yang diharapkan', () {
      final excel = _decode(_build());

      expect(excel.tables.keys.toList(), ReportExcelBuilder.sheetOrder);
      expect(excel.tables.containsKey('Sheet1'), isFalse);
    });

    test('sheet Ringkasan memuat angka sebagai sel bertipe angka', () {
      final sheet = _decode(_build())[ReportExcelBuilder.sheetSummary];

      final netSales = _rowWithLabel(sheet, 'Penjualan bersih (tanpa pajak)');
      expect(netSales, isNotNull);
      expect(_intAt(netSales!, 1), 300000);

      final tax = _rowWithLabel(sheet, 'Pajak (kewajiban, bukan pendapatan)');
      expect(_intAt(tax!, 1), 33000);

      final gross = _rowWithLabel(sheet, 'Penerimaan bruto (termasuk pajak)');
      expect(_intAt(gross!, 1), 333000);

      final operating = _rowWithLabel(sheet, 'Hasil operasional');
      expect(_intAt(operating!, 1), 250000);

      // Angka bukan teks: pembaca Excel bisa menjumlahkannya.
      expect(operating[1]?.value, isA<IntCellValue>());
    });

    test('header setiap sheet mencantumkan periode dan cabang', () {
      final excel = _decode(_build());

      for (final name in ReportExcelBuilder.sheetOrder) {
        final sheet = excel[name];
        final texts = sheet.rows
            .expand((row) => row)
            .whereType<Data>()
            .map((data) => data.value)
            .whereType<TextCellValue>()
            .map((value) => value.value.text ?? '')
            .toList();

        expect(
          texts.any((text) => text.contains('01 Nov 2026 - 03 Nov 2026')),
          isTrue,
          reason: 'sheet $name harus mencantumkan periode',
        );
        expect(
          texts.any((text) => text.contains('Cabang Utama')),
          isTrue,
          reason: 'sheet $name harus mencantumkan cabang',
        );
      }
    });

    test('sheet Harian memakai tanggal bertipe dan total cocok', () {
      final sheet = _decode(_build())[ReportExcelBuilder.sheetDaily];

      final dateCells = sheet.rows
          .expand((row) => row)
          .whereType<Data>()
          .map((data) => data.value)
          .whereType<DateCellValue>()
          .toList();
      expect(dateCells, hasLength(3));
      expect(dateCells.first.year, 2026);
      expect(dateCells.first.month, 11);
      expect(dateCells.first.day, 1);

      final total = _rowWithLabel(sheet, 'Total');
      expect(total, isNotNull);
      expect(_intAt(total!, 1), 300000); // penjualan bersih
      expect(_intAt(total, 2), 33000); // pajak
      expect(_intAt(total, 3), 333000); // penerimaan bruto
      expect(_intAt(total, 4), 50000); // pengeluaran
      expect(_intAt(total, 5), 250000); // hasil operasional
      expect(_intAt(total, 6), 4); // jumlah transaksi
    });

    test('total harian sama dengan total ringkasan', () {
      final excel = _decode(_build());
      final dailyTotal = _rowWithLabel(
        excel[ReportExcelBuilder.sheetDaily],
        'Total',
      )!;
      final summaryNet = _rowWithLabel(
        excel[ReportExcelBuilder.sheetSummary],
        'Penjualan bersih (tanpa pajak)',
      )!;

      expect(_intAt(dailyTotal, 1), _intAt(summaryNet, 1));
    });

    test('sheet Metode Bayar memuat kas fisik terpisah dari non-tunai', () {
      final sheet = _decode(_build())[ReportExcelBuilder.sheetPayment];
      final total = _rowWithLabel(sheet, 'Total');

      expect(_intAt(total!, 3), 33000); // pajak
      expect(_intAt(total, 4), 333000); // penerimaan bruto
      expect(_intAt(total, 5), 200000); // kas fisik dari ledger
      // Kas fisik tidak boleh sama dengan penerimaan bruto (ada non-tunai).
      expect(_intAt(total, 5), isNot(_intAt(total, 4)));
    });

    test('sheet Produk dan Pengeluaran memakai tipe sel yang benar', () {
      final excel = _decode(_build());

      final products = excel[ReportExcelBuilder.sheetProducts];
      final productTotal = _rowWithLabel(products, 'Total');
      expect(_intAt(productTotal!, 2), 9); // jumlah terjual
      expect(_intAt(productTotal, 3), 315000); // subtotal item

      final expenses = excel[ReportExcelBuilder.sheetExpenses];
      final expenseTotal = _rowWithLabel(expenses, 'Total');
      expect(_intAt(expenseTotal!, 3), 50000);

      final expenseDates = expenses.rows
          .expand((row) => row)
          .whereType<Data>()
          .map((data) => data.value)
          .whereType<DateCellValue>()
          .toList();
      expect(expenseDates, hasLength(2));
    });

    test('sheet Transaksi memuat nota dan total laporan', () {
      final sheet = _decode(_build())[ReportExcelBuilder.sheetTransactions];

      final invoices = sheet.rows
          .expand((row) => row)
          .whereType<Data>()
          .map((data) => data.value)
          .whereType<TextCellValue>()
          .map((value) => value.value.text ?? '')
          .toList();
      expect(invoices, contains('INV-20261101-001'));
      expect(invoices, contains('INV-20261103-002'));

      final total = _rowWithLabel(sheet, 'Total laporan');
      expect(_intAt(total!, 6), 333000);
    });

    test('sheet Rekonsiliasi menjelaskan selisih, bukan menyembunyikannya', () {
      final sheet = _decode(_build())[ReportExcelBuilder.sheetReconciliation];

      final texts = sheet.rows
          .expand((row) => row)
          .whereType<Data>()
          .map((data) => data.value)
          .whereType<TextCellValue>()
          .map((value) => value.value.text ?? '')
          .toList();

      expect(texts, contains('Pajak'));
      expect(texts, contains('Selisih'));
      expect(
        texts.any((text) => text.contains('Ada selisih yang perlu dijelaskan')),
        isTrue,
      );
      expect(
        texts.any(
          (text) =>
              text.contains('penjualan tunai dikurangi pengeluaran uang laci'),
        ),
        isTrue,
        reason: 'catatan kas harus membedakan sumber uang laci',
      );
    });

    test('cakupan organisasi menyatakan daftar nota tidak ditampilkan', () {
      final report = FinancialReport(
        meta: FinancialReportMeta(
          startDate: DateTime(2026, 11, 1),
          endDate: DateTime(2026, 11, 1),
          timezone: 'Asia/Jakarta',
          scope: ReportScope.organization,
          storeIds: const ['st1', 'st2'],
          storeNames: const ['Cabang Utama', 'Cabang Dua'],
          registerId: null,
          shiftId: null,
          paymentMethod: null,
          expensesIncluded: true,
          days: 1,
          generatedAt: DateTime(2026, 11, 1),
        ),
        totals: const FinancialReportTotals(),
      );

      final excel = _decode(
        ReportExcelBuilder.buildWorkbook(
          report: report,
          context: const ReportExcelContext(
            periodTitle: 'Laporan Keuangan Harian',
            periodRange: '01 Nov 2026',
            storeLabel: 'Cabang Utama, Cabang Dua',
            scopeLabel: 'Semua cabang',
          ),
          settings: SettingsState.initial(),
        ),
      );

      final texts = excel[ReportExcelBuilder.sheetTransactions].rows
          .expand((row) => row)
          .whereType<Data>()
          .map((data) => data.value)
          .whereType<TextCellValue>()
          .map((value) => value.value.text ?? '')
          .toList();

      expect(
        texts.any(
          (text) =>
              text.contains('tidak ditampilkan pada cakupan semua cabang'),
        ),
        isTrue,
      );
    });

    test('filter register aktif menjelaskan cakupan pengeluaran M2D', () {
      final report = FinancialReport(
        meta: FinancialReportMeta(
          startDate: DateTime(2026, 11, 1),
          endDate: DateTime(2026, 11, 1),
          timezone: 'Asia/Jakarta',
          scope: ReportScope.store,
          storeIds: const ['st1'],
          storeNames: const ['Cabang Utama'],
          registerId: 'rg-12345678',
          shiftId: null,
          paymentMethod: null,
          expensesIncluded: true,
          expensesScope: 'shift_filtered',
          days: 1,
          generatedAt: DateTime(2026, 11, 1),
        ),
        totals: const FinancialReportTotals(netSales: 100000),
      );

      final excel = _decode(
        ReportExcelBuilder.buildWorkbook(
          report: report,
          context: ReportExcelContext.fromReport(
            report: report,
            filter: ReportFilterState(
              startDate: DateTime(2026, 11, 1),
              endDate: DateTime(2026, 11, 1),
            ),
            settings: SettingsState.initial(),
          ),
          settings: SettingsState.initial(),
        ),
      );

      final summaryTexts = excel[ReportExcelBuilder.sheetSummary].rows
          .expand((row) => row)
          .whereType<Data>()
          .map((data) => data.value)
          .whereType<TextCellValue>()
          .map((value) => value.value.text ?? '')
          .toList();

      expect(
        summaryTexts.any(
          (text) => text.contains(
            'hanya memuat pengeluaran yang tercatat di laci atau sesi tersebut',
          ),
        ),
        isTrue,
      );
      expect(
        summaryTexts.any((text) => text.contains('Ada selisih')),
        isFalse,
        reason: 'tanpa pemeriksaan gagal, ringkasan harus menyebut Seimbang',
      );
    });
  });
}
