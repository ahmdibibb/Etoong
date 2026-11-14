import 'package:flutter_test/flutter_test.dart';

import 'package:etoong/models/financial_report.dart';

/// Payload contoh meniru bentuk JSON yang benar-benar dikirim RPC
/// `get_financial_report` (lihat `supabase/migrations/
/// 20261113000100_phase2_09_financial_reports.sql`).
Map<String, dynamic> _reportJson({bool expensesIncluded = true}) => {
  'meta': {
    'start_date': '2026-11-01',
    'end_date': '2026-11-03',
    'timezone': 'Asia/Jakarta',
    'scope': 'store',
    'store_ids': ['st1'],
    'store_names': ['Cabang Utama'],
    'register_id': null,
    'shift_id': null,
    'payment_method': null,
    'expenses_included': expensesIncluded,
    'expenses_scope': 'all',
    'days': 3,
    'generated_at': '2026-11-03T10:00:00+00:00',
  },
  'totals': {
    'net_sales': 300000,
    'discounts': 15000,
    'tax': 33000,
    'gross_receipts': 333000,
    'cash_receipts': 200000,
    'non_cash_receipts': 133000,
    'expenses': 50000,
    'drawer_expenses': 20000,
    'non_drawer_expenses': 30000,
    'cash_remaining': 180000,
    'operating_result': 250000,
    'transaction_count': 4,
    'average_ticket': 75000,
    'voided_count': 1,
    'voided_amount': 25000,
    'product_subtotal': 315000,
    'product_quantity': 9,
    'cash_ledger_net': 200000,
    'opening_cash_total': 100000,
  },
  'payment_methods': [
    {
      'method': 'Cash',
      'count': 2,
      'net_sales': 180000,
      'tax': 19800,
      'gross': 199800,
      'cash_impact': 199800,
    },
    {
      'method': 'Transfer',
      'count': 2,
      'net_sales': 120000,
      'tax': 13200,
      'gross': 133200,
      'cash_impact': 0,
    },
  ],
  'daily': [
    {
      'date': '2026-11-01',
      'net_sales': 100000,
      'tax': 11000,
      'gross': 111000,
      'expenses': 20000,
      'operating_result': 80000,
      'transaction_count': 2,
    },
    {
      'date': '2026-11-02',
      'net_sales': 0,
      'tax': 0,
      'gross': 0,
      'expenses': 0,
      'operating_result': 0,
      'transaction_count': 0,
    },
    {
      'date': '2026-11-03',
      'net_sales': 200000,
      'tax': 22000,
      'gross': 222000,
      'expenses': 30000,
      'operating_result': 170000,
      'transaction_count': 2,
    },
  ],
  'hourly': [
    {'hour': 9, 'net_sales': 100000, 'transaction_count': 1},
    {'hour': 10, 'net_sales': 200000, 'transaction_count': 3},
  ],
  'products': [
    {'product_name': 'Kopi Susu', 'quantity': 6, 'revenue': 108000},
    {'product_name': 'Croissant', 'quantity': 3, 'revenue': 75000},
  ],
  'expenses': [
    {
      'id': 'ex1',
      'date': '2026-11-01',
      'category_id': 'cat1',
      'category': 'Bahan Baku',
      'category_icon': '📦',
      'description': 'Susu UHT',
      'amount': 20000,
      'store_id': 'st1',
      'fund_source': 'drawer',
      'fund_source_note': 'kas depan',
      'shift_id': 'sh1',
      'register_id': 'rg1',
      'created_at': '2026-11-01T03:00:00+00:00',
    },
    {
      'id': 'ex2',
      'date': '2026-11-03',
      'category_id': null,
      'category': null,
      'category_icon': null,
      'description': null,
      'amount': 30000,
      'store_id': 'st1',
      'created_at': null,
    },
  ],
  'reconciliation': {
    'balanced': false,
    'checks': [
      {
        'name': 'net_sales',
        'ledger': 300000,
        'source': 300000,
        'difference': 0,
        'matches': true,
      },
      {
        'name': 'tax',
        'ledger': 33000,
        'source': 30000,
        'difference': 3000,
        'matches': false,
      },
    ],
  },
};

void main() {
  group('FinancialReport.fromJson', () {
    test('membaca meta, totals, dan penanda pengeluaran', () {
      final report = FinancialReport.fromJson(_reportJson());

      expect(report.meta.scope, ReportScope.store);
      expect(report.meta.storeLabel, 'Cabang Utama');
      expect(report.meta.timezone, 'Asia/Jakarta');
      expect(report.meta.days, 3);
      expect(report.meta.expensesIncluded, isTrue);
      expect(report.meta.expensesScope, 'all');
      expect(report.meta.startDate, DateTime(2026, 11, 1));
      expect(report.meta.endDate, DateTime(2026, 11, 3));

      expect(report.totals.netSales, 300000);
      expect(report.totals.discounts, 15000);
      expect(report.totals.tax, 33000);
      expect(report.totals.grossReceipts, 333000);
      expect(report.totals.operatingResult, 250000);
      expect(report.totals.drawerExpenses, 20000);
      expect(report.totals.nonDrawerExpenses, 30000);
      expect(report.totals.cashRemaining, 180000);
      expect(report.totals.transactionCount, 4);
      expect(report.totals.voidedCount, 1);
      expect(report.totals.cashLedgerNet, 200000);
    });

    test('penjualan bersih + pajak = penerimaan bruto', () {
      final totals = FinancialReport.fromJson(_reportJson()).totals;
      expect(totals.netSales + totals.tax, totals.grossReceipts);
    });

    test('hasil operasional = penjualan bersih - pengeluaran', () {
      final totals = FinancialReport.fromJson(_reportJson()).totals;
      expect(totals.netSales - totals.expenses, totals.operatingResult);
    });

    test('membaca baris harian lengkap termasuk hari nol', () {
      final report = FinancialReport.fromJson(_reportJson());
      expect(report.daily, hasLength(3));
      expect(report.daily[1].netSales, 0);
      expect(report.daily[1].transactionCount, 0);
      expect(report.daily[2].operatingResult, 170000);
    });

    test('membaca deret per jam dan memilihnya untuk rentang satu hari', () {
      final report = FinancialReport.fromJson(_reportJson());
      expect(report.hourly, hasLength(2));
      // `days = 3` → grafik memakai deret harian.
      expect(report.usesHourlySeries, isFalse);

      final singleDay = FinancialReport.fromJson({
        ..._reportJson(),
        'meta': {
          ...(_reportJson()['meta'] as Map<String, dynamic>),
          'days': 1,
        },
      });
      expect(singleDay.usesHourlySeries, isTrue);
    });

    test('membaca pengeluaran dengan kategori kosong sebagai Lain-lain', () {
      final report = FinancialReport.fromJson(_reportJson());
      expect(report.expenses, hasLength(2));
      expect(report.expenses.first.displayCategory, 'Bahan Baku');
      expect(report.expenses.first.categoryIcon, '📦');
      expect(report.expenses.first.fundSource, 'drawer');
      expect(report.expenses.first.fundSourceNote, 'kas depan');
      expect(report.expenses.first.shiftId, 'sh1');
      expect(report.expenses.first.registerId, 'rg1');
      expect(report.expenses.last.displayCategory, 'Lain-lain');
      expect(report.expenses.last.createdAt, isNull);
    });

    test('membaca rekonsiliasi dan hanya melaporkan pemeriksaan gagal', () {
      final report = FinancialReport.fromJson(_reportJson());
      expect(report.reconciliation.balanced, isFalse);
      expect(report.reconciliation.checks, hasLength(2));
      expect(report.reconciliation.failingChecks, hasLength(1));
      expect(report.reconciliation.failingChecks.single.name, 'tax');
      expect(report.reconciliation.failingChecks.single.difference, 3000);
      expect(report.reconciliation.failingChecks.single.label, 'Pajak');
    });

    test('paymentMethod mengembalikan nol untuk metode yang tidak dipakai', () {
      final report = FinancialReport.fromJson(_reportJson());
      expect(report.paymentMethod('Cash').gross, 199800);
      expect(report.paymentMethod('EDC').gross, 0);
      expect(report.paymentMethod('EDC').count, 0);
    });

    test('payload kosong tidak melempar dan dianggap kosong', () {
      final report = FinancialReport.fromJson(const {});
      expect(report.isEmpty, isTrue);
      expect(report.totals.netSales, 0);
      expect(report.paymentMethods, isEmpty);
      expect(report.reconciliation.balanced, isTrue);
      expect(report.meta.timezone, 'Asia/Jakarta');
    });

    test('meta.expensesIncluded false terbaca saat filter register aktif', () {
      final report = FinancialReport.fromJson(_reportJson(expensesIncluded: false));
      expect(report.meta.expensesIncluded, isFalse);
    });

    test('nilai numerik berbentuk string tetap terbaca', () {
      final report = FinancialReport.fromJson({
        'totals': {'net_sales': '150000', 'tax': '16500'},
      });
      expect(report.totals.netSales, 150000);
      expect(report.totals.tax, 16500);
    });
  });

  group('FinancialShiftReconciliation.fromJson', () {
    test('memisahkan kas diharapkan, selisih, dan kas fisik', () {
      final reconciliation = FinancialShiftReconciliation.fromJson({
        'shift_id': 'sh1',
        'status': 'closed',
        'store_id': 'st1',
        'register_id': 'rg1',
        'shift_number': 'Shift 1',
        'expected_cash': 300000,
        'cash_variance': -5000,
        'cash_on_hand': 295000,
        'balanced': false,
        'checks': [
          {
            'name': 'expected_cash',
            'ledger': 300000,
            'recorded': 300000,
            'difference': 0,
            'matches': true,
          },
          {
            'name': 'cash_variance',
            'ledger': -5000,
            'recorded': 0,
            'difference': -5000,
            'matches': false,
          },
        ],
      });

      expect(reconciliation.shiftId, 'sh1');
      expect(reconciliation.expectedCash, 300000);
      expect(reconciliation.cashVariance, -5000);
      expect(reconciliation.cashOnHand, 295000);
      expect(reconciliation.failingChecks.single.label, 'Selisih kas');
    });
  });
}
