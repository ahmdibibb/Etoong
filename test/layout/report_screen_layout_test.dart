import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthState;

import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/cash_shift/models/cash_shift.dart';
import 'package:etoong/features/cash_shift/providers/cash_shift_providers.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/models/financial_report.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/branch_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/register_provider.dart';
import 'package:etoong/providers/report_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/screens/reports/report_screen.dart';

/// Data panjang & nominal besar: nama produk 60 karakter, nama cabang panjang,
/// dan nominal ratusan juta. Semua harus tetap terbaca tanpa overflow pada
/// text scale sampai 2.0 — batas yang diminta roadmap.
FinancialReport _longReport({
  bool balanced = true,
  String expensesScope = 'all',
}) {
  final day = DateTime(2026, 11, 4);
  const longName =
      'Kopi Susu Gula Aren Spesial dengan Topping Cokelat dan Keju Parut';

  return FinancialReport(
    meta: FinancialReportMeta(
      startDate: day,
      endDate: day,
      timezone: 'Asia/Jakarta',
      scope: ReportScope.store,
      storeIds: const ['st1'],
      storeNames: const [
        'Cabang Utama Jalan Merdeka Nomor 123 Kelurahan Sukamaju',
      ],
      registerId: null,
      shiftId: null,
      paymentMethod: null,
      expensesIncluded: true,
      expensesScope: expensesScope,
      days: 1,
      generatedAt: day,
    ),
    totals: const FinancialReportTotals(
      netSales: 987654321,
      discounts: 12345678,
      tax: 108641975,
      grossReceipts: 1096296296,
      cashReceipts: 500000000,
      nonCashReceipts: 596296296,
      expenses: 123456789,
      drawerExpenses: 23456789,
      nonDrawerExpenses: 100000000,
      cashRemaining: 476543211,
      operatingResult: 864197532,
      transactionCount: 1234,
      averageTicket: 800000,
      voidedCount: 12,
      voidedAmount: 9876543,
      productSubtotal: 1000000000,
      productQuantity: 4321,
      cashLedgerNet: 500000000,
      openingCashTotal: 100000000,
    ),
    paymentMethods: const [
      FinancialPaymentMethodRow(
        method: 'Cash',
        count: 600,
        netSales: 450000000,
        tax: 49500000,
        gross: 499500000,
        cashImpact: 499500000,
      ),
      FinancialPaymentMethodRow(
        method: 'EDC',
        count: 400,
        netSales: 350000000,
        tax: 38500000,
        gross: 388500000,
      ),
      FinancialPaymentMethodRow(
        method: 'Transfer',
        count: 234,
        netSales: 187654321,
        tax: 20641975,
        gross: 208296296,
      ),
    ],
    daily: [
      FinancialDailyRow(
        date: day,
        netSales: 987654321,
        tax: 108641975,
        gross: 1096296296,
        expenses: 123456789,
        operatingResult: 864197532,
        transactionCount: 1234,
      ),
    ],
    hourly: const [
      FinancialHourlyRow(hour: 9, netSales: 400000000, transactionCount: 500),
      FinancialHourlyRow(hour: 10, netSales: 587654321, transactionCount: 734),
    ],
    products: const [
      FinancialProductRow(
        productName: longName,
        quantity: 987,
        revenue: 876543210,
      ),
      FinancialProductRow(
        productName: 'Croissant Cokelat Keju',
        quantity: 123,
        revenue: 123456789,
      ),
    ],
    expenses: [
      FinancialExpenseRow(
        id: 'ex1',
        date: day,
        categoryName: 'Bahan Baku dan Perlengkapan Operasional Harian',
        categoryIcon: '📦',
        description:
            'Pembelian susu UHT, gula aren, cup plastik, dan sedotan kertas',
        amount: 123456789,
        fundSource: 'drawer',
        fundSourceNote: 'kas depan',
        createdAt: day,
      ),
    ],
    reconciliation: balanced
        ? FinancialReconciliation.empty
        : const FinancialReconciliation(
            balanced: false,
            checks: [
              FinancialReconciliationCheck(
                name: 'tax',
                ledger: 108641975,
                source: 100000000,
                difference: 8641975,
                matches: false,
              ),
            ],
          ),
  );
}

class _FakeSettings extends SettingsNotifier {
  @override
  SettingsState build() => SettingsState.initial().copyWith(
    storeName: 'Cabang Utama Jalan Merdeka Nomor 123',
    isLoaded: true,
  );
}

class _EmptyActiveShift extends ActiveShiftNotifier {
  @override
  Future<CashShift?> build() async => null;
}

class _EmptyBranches extends BranchesNotifier {
  @override
  Future<List<Branch>> build() async => const [];
}

class _EmptyShiftHistory extends ShiftHistoryNotifier {
  @override
  Future<List<CashShift>> build() async => const [];
}

class _ReportsAccess extends StoreAccessNotifier {
  @override
  Future<StoreAccess> build() async => const StoreAccess(
    role: StoreRole.owner,
    permissions: {Perm.reportsView, Perm.posSell},
  );
}

Future<void> _pump(
  WidgetTester tester, {
  required Size size,
  required double fontScale,
  required FinancialReport report,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        currentUserProvider.overrideWithValue(null),
        currentUserIdProvider.overrideWithValue(null),
        authStateProvider.overrideWith(
          (ref) => const Stream<AuthState>.empty(),
        ),
        settingsProvider.overrideWith(_FakeSettings.new),
        storeAccessProvider.overrideWith(_ReportsAccess.new),
        activeShiftProvider.overrideWith(_EmptyActiveShift.new),
        branchesProvider.overrideWith(_EmptyBranches.new),
        authorizedRegistersProvider.overrideWith((ref) async => const []),
        shiftHistoryProvider.overrideWith(_EmptyShiftHistory.new),
        reportDataProvider.overrideWith((ref) async => report),
        reportTransactionsProvider.overrideWith((ref) async => const []),
      ],
      child: MaterialApp(
        theme: ThemeData(
          fontFamily: 'Inter',
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0F172A)),
        ),
        home: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(fontScale),
          ),
          child: const ReportScreen(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID', null);
  });

  const viewports = [
    Size(360, 800),
    Size(430, 932),
    Size(600, 960),
    Size(800, 1280),
    Size(1280, 800),
  ];

  group('ReportScreen — data panjang & text scale', () {
    for (final size in viewports) {
      for (final scale in const [1.0, 1.5, 2.0]) {
        testWidgets(
          '${size.width.toInt()}x${size.height.toInt()} skala $scale tanpa overflow',
          (tester) async {
            await _pump(
              tester,
              size: size,
              fontScale: scale,
              report: _longReport(),
            );

            expect(tester.takeException(), isNull);
            expect(find.text('Laporan'), findsOneWidget);
          },
        );
      }
    }
  });

  testWidgets('banner rekonsiliasi tampil dan menyebut selisihnya', (
    tester,
  ) async {
    await _pump(
      tester,
      size: const Size(390, 844),
      fontScale: 1.0,
      report: _longReport(balanced: false),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('Rekonsiliasi belum seimbang'), findsOneWidget);
    expect(find.textContaining('Pajak'), findsWidgets);
    expect(find.textContaining('selisih'), findsWidgets);
  });

  testWidgets('laporan kosong menampilkan keadaan kosong yang jujur', (
    tester,
  ) async {
    await _pump(
      tester,
      size: const Size(390, 844),
      fontScale: 1.0,
      report: FinancialReport(
        meta: FinancialReportMeta(
          startDate: DateTime(2026, 11, 4),
          endDate: DateTime(2026, 11, 4),
          timezone: 'Asia/Jakarta',
          scope: ReportScope.store,
          storeIds: const ['st1'],
          storeNames: const ['Cabang Utama'],
          registerId: null,
          shiftId: null,
          paymentMethod: null,
          expensesIncluded: true,
          days: 1,
          generatedAt: DateTime(2026, 11, 4),
        ),
        totals: const FinancialReportTotals(),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('Belum ada transaksi pada periode ini'), findsOneWidget);
    expect(
      find.textContaining('Angka nol berarti tidak ada penjualan tercatat'),
      findsOneWidget,
    );
  });

  testWidgets('label angka memakai definisi penjualan bersih', (tester) async {
    await _pump(
      tester,
      size: const Size(430, 932),
      fontScale: 1.0,
      report: _longReport(),
    );

    expect(find.text('Hasil Operasional'), findsOneWidget);
    expect(find.text('Penjualan bersih'), findsOneWidget);
    expect(find.text('Sisa kas tunai'), findsOneWidget);
    expect(find.text('Pajak (kewajiban, bukan pendapatan)'), findsOneWidget);
    expect(find.text('Penerimaan bruto termasuk pajak'), findsWidgets);
    // Kas fisik terpisah dari penerimaan bruto.
    expect(find.text('Kas fisik dari ledger'), findsOneWidget);
  });

  testWidgets('filter shift menjelaskan cakupan pengeluaran M2D', (
    tester,
  ) async {
    await _pump(
      tester,
      size: const Size(390, 844),
      fontScale: 1.0,
      report: _longReport(expensesScope: 'shift_filtered'),
    );

    expect(
      find.textContaining(
        'Filter register atau shift memuat pengeluaran yang tercatat',
      ),
      findsOneWidget,
    );
  });
}
