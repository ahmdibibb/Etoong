import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthState;
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/cash_shift/models/cash_shift.dart';
import 'package:etoong/features/cash_shift/models/cash_shift_report.dart';
import 'package:etoong/features/cash_shift/providers/cash_shift_providers.dart';
import 'package:etoong/features/cash_shift/repositories/cash_shift_repository.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/models/financial_report.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/branch_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/register_provider.dart';
import 'package:etoong/providers/report_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/providers/workspace_provider.dart';
import 'package:etoong/screens/reports/report_screen.dart';
import 'package:etoong/screens/reports/widgets/close_report_history_tile.dart';
import 'package:etoong/widgets/anchored_select.dart';
import 'package:etoong/screens/reports/widgets/report_revenue_chart.dart';
import 'package:etoong/services/financial_report_service.dart';
import 'package:fl_chart/fl_chart.dart';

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

class _TestBranches extends BranchesNotifier {
  static const outlets = [
    Branch(
      id: 'st1',
      name: 'Outlet Aktif dengan Nama Sangat Panjang',
      organizationId: 'org',
      organizationName: 'Usaha',
      isActive: true,
      isCurrent: true,
      role: 'owner',
      inventoryEnabled: true,
      canManage: true,
    ),
    Branch(
      id: 'st2',
      name: 'Outlet Seberang dengan Nama Sangat Panjang',
      organizationId: 'org',
      organizationName: 'Usaha',
      isActive: true,
      isCurrent: false,
      role: 'owner',
      inventoryEnabled: true,
      canManage: true,
    ),
  ];

  @override
  Future<List<Branch>> build() async => outlets;

  @override
  Future<String?> switchBranch(String storeId) async {
    state = AsyncData([
      for (final outlet in outlets)
        outlet.copyWith(isCurrent: outlet.id == storeId),
    ]);
    return null;
  }
}

Map<String, Object?> _shiftRow(int i, {String storeId = 'st1'}) => {
  'shift_id': 'shift-$i',
  'store_id': storeId,
  'store_name': _TestBranches.outlets
      .firstWhere((outlet) => outlet.id == storeId)
      .name,
  'register_id': 'register-$storeId',
  'register_code': 'REG-01',
  'opened_by_name': 'Nama pembuka laci yang panjang sekali',
  'opened_at': '2026-11-04T00:00:00.123456Z',
  'closed_by_name': i == 0 ? null : 'Nama penutup laci yang panjang sekali',
  'closed_at': i == 0 ? null : '2026-11-04T08:00:00Z',
  'status': i == 0 ? 'open' : 'closed',
  'is_stale': i == 0,
  'opening_cash': 0,
  'closing_cash': i == 0 ? null : 100000,
  'cash_difference': i == 0 ? null : -5000,
};

class _EmptyShiftHistory extends ShiftHistoryNotifier {
  @override
  Future<List<CashShift>> build() async => const [];
}

class _ShiftRepository extends CashShiftRepository {
  _ShiftRepository({this.paginate = false});

  final bool paginate;
  final requests = <({List<String>? outlets, CashShiftReport? before})>[];
  final details = <String>[];

  @override
  Future<List<CashShiftReport>> fetchShiftReports({
    required List<String>? storeIds,
    required DateTime start,
    required DateTime end,
    CashShiftReport? before,
    required int limit,
  }) async {
    requests.add((outlets: storeIds, before: before));
    final rows = [
      if (before != null)
        _shiftRow(limit)
      else if (storeIds != null)
        _shiftRow(0, storeId: storeIds.single)
      else ...[
        _shiftRow(0, storeId: 'st2'),
        for (var i = 1; i < (paginate ? limit : 2); i++) _shiftRow(i),
      ],
    ];
    return rows.map(CashShiftReport.fromJson).toList();
  }

  @override
  Future<CashShift> fetchSummary(String shiftId) async {
    details.add(shiftId);
    return CashShift(
      id: shiftId,
      storeId: 'st2',
      shiftNumber: 'SH-DETAIL',
      status: 'open',
      openingCash: 0,
      expectedCash: 2000,
      openedAt: DateTime.utc(2026, 11, 4),
    );
  }
}

class _ReportService extends FinancialReportService {
  final stores = <String?>[];

  @override
  Future<FinancialReport> fetchReport({
    required DateTime start,
    required DateTime end,
    ReportScope scope = ReportScope.store,
    String? storeId,
    String? registerId,
    String? shiftId,
    String? paymentMethod,
  }) async {
    stores.add(storeId);
    return FinancialReport.fromJson({});
  }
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
  _ShiftRepository? shifts,
  _ReportService? reportService,
  bool central = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        currentUserProvider.overrideWithValue(null),
        currentUserIdProvider.overrideWithValue(null),
        cashierModeProvider.overrideWithValue(false),
        workspaceProvider.overrideWith(
          () => WorkspaceNotifier(
            central ? OwnerWorkspace.pusat : OwnerWorkspace.outlet,
          ),
        ),
        authStateProvider.overrideWith(
          (ref) => const Stream<AuthState>.empty(),
        ),
        settingsProvider.overrideWith(_FakeSettings.new),
        storeAccessProvider.overrideWith(_ReportsAccess.new),
        activeShiftProvider.overrideWith(_EmptyActiveShift.new),
        branchesProvider.overrideWith(_TestBranches.new),
        authorizedRegistersProvider.overrideWith((ref) async => const []),
        shiftHistoryProvider.overrideWith(_EmptyShiftHistory.new),
        if (reportService == null)
          reportDataProvider.overrideWith((ref) async => report),
        if (reportService != null)
          financialReportServiceProvider.overrideWithValue(reportService),
        cashShiftRepositoryProvider.overrideWithValue(
          shifts ?? _ShiftRepository(),
        ),
        reportTransactionsProvider.overrideWith((ref) async => const []),
      ],
      child: MaterialApp(
        theme: ThemeData(
          fontFamily: 'Inter',
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0F172A)),
        ),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(fontScale)),
          child: child!,
        ),
        home: const ReportScreen(),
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
    Size(1024, 720),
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
            expect(find.text('Outlet'), findsOneWidget);
            expect(find.text('Buka & Tutup Kasir'), findsOneWidget);
            for (final tooltip in ['Ekspor Excel', 'Ekspor PDF']) {
              final target = tester.getSize(find.byTooltip(tooltip));
              expect(target.width, greaterThanOrEqualTo(48));
              expect(target.height, greaterThanOrEqualTo(48));
            }
            expect(
              find.text('Total pengeluaran 04 Nov 2026: Rp 123.456.789'),
              findsOneWidget,
            );
            final outlet = find.byKey(const ValueKey('report-outlet-filter'));
            final dropdown = find.descendant(
              of: outlet,
              matching: find.byKey(const ValueKey('anchored-select-trigger')),
            );
            expect(tester.getSize(dropdown).height, greaterThanOrEqualTo(48));
            await tester.tap(dropdown);
            await tester.pumpAndSettle();
            await tester.tap(
              find.widgetWithText(
                MenuItemButton,
                _TestBranches.outlets.last.name,
              ),
            );
            await tester.pumpAndSettle();
            final advanced = find
                .textContaining('Filter laporan')
                .hitTestable();
            await tester.tap(advanced);
            await tester.pumpAndSettle();
            final apply = find.widgetWithText(
              ElevatedButton,
              'Terapkan filter',
            );
            await tester.ensureVisible(apply);
            await tester.pumpAndSettle();
            expect(tester.getSize(apply).height, greaterThanOrEqualTo(48));
            await tester.tap(apply);
            await tester.pumpAndSettle();
            final chart = tester.widget<LineChart>(
              find.descendant(
                of: find.byType(ReportRevenueChart),
                matching: find.byType(LineChart),
              ),
            );
            expect(
              chart.data.lineBarsData.single.color,
              ReportRevenueChart.incomeColor,
            );
            expect(chart.data.lineBarsData.single.spots.map((spot) => spot.y), [
              400000000,
              587654321,
            ]);
            expect(find.text('Masih terbuka · Kasir kemarin'), findsOneWidget);
            final tile = find.byType(CloseReportHistoryTile).last;
            await tester.ensureVisible(tile);
            await tester.pumpAndSettle();
            expect(tester.getSize(tile).height, greaterThanOrEqualTo(48));
            await tester.tap(tile);
            await tester.pumpAndSettle();
            expect(
              find.text('Masuk outlet untuk melihat detail?'),
              findsOneWidget,
            );
            final confirm = find.widgetWithText(FilledButton, 'Masuk outlet');
            expect(tester.getSize(confirm).height, greaterThanOrEqualTo(48));
            await tester.tap(confirm);
            await tester.pumpAndSettle();
            expect(find.text('Detail buka & tutup kasir'), findsOneWidget);
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  });

  test(
    'Repository laporan mengirim p_store_id, tanggal WIB dan keyset lengkap',
    () async {
      final calls = <String, Map<String, dynamic>>{};
      final api = SupabaseClient(
        'https://example.test',
        'anon',
        httpClient: MockClient((request) async {
          final rpc = request.url.pathSegments.last;
          final params = jsonDecode(request.body) as Map<String, dynamic>;
          calls[rpc] = params;
          final Object data = switch (rpc) {
            'get_financial_report' => <String, Object>{},
            'list_cash_shift_reports' => [_shiftRow(0, storeId: 'st2')],
            _ => throw StateError(rpc),
          };
          return http.Response(
            jsonEncode(data),
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }),
      );
      addTearDown(api.dispose);
      final day = DateTime.utc(2026, 11, 4);
      await FinancialReportService(client: api).fetchReport(
        start: day,
        end: day,
        scope: ReportScope.organization,
        storeId: 'st2',
      );
      await CashShiftRepository(client: api).fetchShiftReports(
        storeIds: ['st2'],
        start: day,
        end: day,
        before: CashShiftReport.fromJson(_shiftRow(0)),
        limit: 30,
      );
      expect(calls['get_financial_report']?['p_store_id'], 'st2');
      expect(calls['list_cash_shift_reports'], {
        'p_store_ids': ['st2'],
        'p_start': '2026-11-04',
        'p_end': '2026-11-04',
        'p_before_opened_at': '2026-11-04T00:00:00.123456Z',
        'p_before_id': 'shift-0',
        'p_limit': 30,
      });
    },
  );

  testWidgets(
    'Filter outlet, halaman lanjut, dan konfirmasi sebelum membuka detail outlet lain',
    (tester) async {
      final shifts = _ShiftRepository(paginate: true);
      final financial = _ReportService();
      await _pump(
        tester,
        size: const Size(360, 800),
        fontScale: 1,
        report: _longReport(),
        shifts: shifts,
        reportService: financial,
      );
      final more = find.widgetWithText(TextButton, 'Muat lagi');
      await tester.ensureVisible(more);
      await tester.pumpAndSettle();
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(shifts.requests.last.before?.id, 'shift-29');
      expect(find.byType(CloseReportHistoryTile), findsNWidgets(31));

      final outletFinder = find.byKey(const ValueKey('report-outlet-filter'));
      final dropdown = find.descendant(
        of: outletFinder,
        matching: find.byKey(const ValueKey('anchored-select-trigger')),
      );
      await tester.ensureVisible(dropdown);
      await tester.pumpAndSettle();
      await tester.tap(dropdown);
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(
          MenuItemButton,
          _TestBranches.outlets.last.name,
        ),
      );
      await tester.pumpAndSettle();
      expect(financial.stores.last, 'st2');
      expect(shifts.requests.last.outlets, ['st2']);
      expect(shifts.requests.last.before, isNull);

      final row = find.textContaining('Dibuka ');
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(find.text('Masuk outlet untuk melihat detail?'), findsOneWidget);
      expect(shifts.details, isEmpty);
      await tester.tap(find.widgetWithText(FilledButton, 'Masuk outlet'));
      await tester.pumpAndSettle();
      expect(find.text('Detail buka & tutup kasir'), findsOneWidget);
      expect(shifts.details, ['shift-0']);
      expect(find.text('Uang seharusnya'), findsOneWidget);
      expect(find.text('Uang dihitung'), findsNothing);
      final selectWidget = find.descendant(
        of: outletFinder,
        matching: find.byType(AnchoredSelect<String>),
      );
      final filter = tester.widget<AnchoredSelect<String>>(selectWidget);
      expect(filter.enabled, isFalse);
      expect(filter.onChanged, isNull);
      expect(tester.takeException(), isNull);
    },
  );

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
        'Filter laci atau sesi kasir hanya memuat pengeluaran',
      ),
      findsOneWidget,
    );
  });
}
