import 'package:etoong/config/app_access.dart';
import 'package:etoong/config/app_router.dart';
import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/activity_log/models/activity_log_entry.dart';
import 'package:etoong/features/activity_log/providers/activity_log_provider.dart';
import 'package:etoong/features/activity_log/repositories/activity_log_repository.dart';
import 'package:etoong/features/business_overview/models/business_overview.dart';
import 'package:etoong/features/business_overview/providers/business_overview_provider.dart';
import 'package:etoong/features/business_overview/repositories/business_overview_repository.dart';
import 'package:etoong/features/business_overview/screens/business_overview_screen.dart';
import 'package:etoong/features/cash_shift/models/cash_shift.dart';
import 'package:etoong/features/cash_shift/providers/cash_register_status_provider.dart';
import 'package:etoong/features/cash_shift/providers/cash_shift_providers.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/employees/models/team_member.dart';
import 'package:etoong/features/employees/providers/team_providers.dart';
import 'package:etoong/features/rekap_kas/providers/rekap_kas_providers.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/models/financial_report.dart';
import 'package:etoong/models/product.dart';
import 'package:etoong/models/profile.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/branch_provider.dart';
import 'package:etoong/providers/connectivity_provider.dart';
import 'package:etoong/providers/product_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/register_provider.dart';
import 'package:etoong/providers/report_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/providers/transaction_provider.dart';
import 'package:etoong/providers/workspace_provider.dart';
import 'package:etoong/services/financial_report_service.dart';
import 'package:etoong/utils/date_range.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../../support/main_navigation_fixtures.dart';

class _FinancialService extends FinancialReportService {
  final calls = <(String, String, ReportScope, String?)>[];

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
    calls.add((
      DateRange.toDateString(start),
      DateRange.toDateString(end),
      scope,
      storeId,
    ));
    return FinancialReport.fromJson({
      'totals': {
        'net_sales': 1250000,
        'transaction_count': 18,
        'voided_count': 2,
        'voided_amount': 75000,
      },
      'daily': [
        {'date': '2026-11-23', 'net_sales': 600},
        {'date': '2026-11-29', 'net_sales': -50},
        {'date': '2026-11-30', 'net_sales': 200},
        {'date': '2026-12-01', 'net_sales': 500},
      ],
    });
  }
}

class _StubOverviewRepo extends BusinessOverviewRepository {
  _StubOverviewRepo(this.loader);

  final Future<BusinessOverview> Function(int days) loader;
  final calls = <int>[];

  @override
  Future<BusinessOverview> fetchOverview({int days = 7}) {
    calls.add(days);
    return loader(days);
  }
}

class _StubActivityRepo extends ActivityLogRepository {
  _StubActivityRepo(this.entries);

  final List<ActivityLogEntry> entries;
  int? lastLimit;

  @override
  Future<List<ActivityLogEntry>> fetchActivityLog({
    List<String>? storeIds,
    String? actorId,
    List<String>? actions,
    List<String>? excludeActions,
    DateTime? beforeCreatedAt,
    String? beforeId,
    int limit = 50,
  }) async {
    lastLimit = limit;
    return entries.take(limit).toList();
  }
}

class _SpyBranchesNotifier extends BranchesNotifier {
  _SpyBranchesNotifier(this.initialBranches);

  final List<Branch> initialBranches;
  final switchedTo = <String>[];

  @override
  Future<List<Branch>> build() async => initialBranches;

  @override
  Future<String?> switchBranch(String storeId) async {
    switchedTo.add(storeId);
    final current = state.asData?.value ?? initialBranches;
    state = AsyncData([
      for (final b in current) b.copyWith(isCurrent: b.id == storeId),
    ]);
    return null;
  }
}

class _FakeTeamNotifier extends TeamListNotifier {
  _FakeTeamNotifier(this.members);

  final List<TeamMember> members;

  @override
  Future<List<TeamMember>> build() async => members;
}

class _FakeAccessNotifier extends StoreAccessNotifier {
  _FakeAccessNotifier(this.role);

  final String role;

  @override
  Future<StoreAccess> build() async => navigationAccess(role);
}

class _FakeSettingsNotifier extends SettingsNotifier {
  @override
  SettingsState build() => SettingsState.initial().copyWith(
    storeName: 'Cabang Utama',
    isLoaded: true,
  );
}

class _FakeProductsNotifier extends ProductsNotifier {
  @override
  Future<List<Product>> build() async => [
    Product(
      id: 'kopi',
      name: 'Kopi Susu',
      category: 'Minuman',
      price: 15000,
      currentStock: 8,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    ),
  ];
}

class _FakeActiveShiftNotifier extends ActiveShiftNotifier {
  @override
  Future<CashShift?> build() async => null;
}

class _FakeShiftHistoryNotifier extends ShiftHistoryNotifier {
  @override
  Future<List<CashShift>> build() async => const [];
}

BusinessOverview _sampleOverview({bool negativeDay = false}) {
  final today = DateTime(2026, 12, 1);
  return BusinessOverview(
    generatedAt: DateTime.utc(2026, 12, 1, 9, 0),
    days: 7,
    totals: const BusinessOverviewTotals(
      netSalesToday: 1250000,
      transactionCountToday: 18,
      voidedCountToday: 2,
      voidedAmountToday: 75000,
      netSalesRange: 6400000,
      openShiftCount: 2,
      staleOpenShiftCount: 1,
      lowStockCount: 3,
    ),
    stores: [
      BusinessOverviewStore(
        storeId: 'outlet',
        name: 'Cabang Utama',
        netSalesToday: 800000,
        transactionCountToday: 12,
        voidedCountToday: 1,
        voidedAmountToday: 50000,
        netSalesRange: 4200000,
        daily: [
          for (var i = 6; i >= 0; i--)
            BusinessOverviewDay(
              date: today.subtract(Duration(days: i)),
              netSales: i == 1 && negativeDay ? -50000 : (7 - i) * 100000,
            ),
        ],
        openShiftCount: 1,
        staleOpenShiftCount: 0,
        lowStockCount: 1,
      ),
      BusinessOverviewStore(
        storeId: 'outlet-b',
        name: 'Cabang Barat',
        netSalesToday: 450000,
        transactionCountToday: 6,
        voidedCountToday: 1,
        voidedAmountToday: 25000,
        netSalesRange: 2200000,
        daily: [
          for (var i = 6; i >= 0; i--)
            BusinessOverviewDay(
              date: today.subtract(Duration(days: i)),
              netSales: i == 1 && negativeDay ? -25000 : (7 - i) * 50000,
            ),
        ],
        openShiftCount: 1,
        staleOpenShiftCount: 1,
        lowStockCount: 2,
      ),
    ],
  );
}

List<Branch> _twoOwnerBranches() => const [
  Branch(
    id: 'outlet',
    organizationId: 'usaha',
    organizationName: 'Usaha Uji',
    name: 'Cabang Utama',
    inventoryEnabled: true,
    isActive: true,
    role: StoreRole.owner,
    isCurrent: true,
    canManage: true,
  ),
  Branch(
    id: 'outlet-b',
    organizationId: 'usaha',
    organizationName: 'Usaha Uji',
    name: 'Cabang Barat',
    inventoryEnabled: true,
    isActive: true,
    role: StoreRole.owner,
    isCurrent: false,
    canManage: true,
  ),
];

Future<(ProviderContainer, GoRouter, _SpyBranchesNotifier, _StubActivityRepo)>
_pumpRouter(
  WidgetTester tester, {
  String role = StoreRole.owner,
  BusinessOverview? overview,
  Object? overviewError,
  bool offline = false,
  List<TeamMember> team = const [],
  _FinancialService? financialService,
}) async {
  tester.view.physicalSize = const Size(393, 852);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final branchesNotifier = _SpyBranchesNotifier(_twoOwnerBranches());
  final activityRepo = _StubActivityRepo([
    for (var i = 0; i < 12; i++)
      ActivityLogEntry(
        id: 'act-$i',
        storeId: i.isEven ? 'outlet' : 'outlet-b',
        storeName: i.isEven ? 'Cabang Utama' : 'Cabang Barat',
        actorId: 'emp-1',
        actorName: 'Budi',
        action: 'shift.opened',
        createdAt: DateTime.utc(2026, 12, 1, 8, 59 - i),
      ),
  ]);
  final overviewRepo = _StubOverviewRepo((_) async {
    if (overviewError != null) throw overviewError;
    return overview ?? _sampleOverview();
  });

  final container = ProviderContainer.test(
    retry: (_, _) => null,
    overrides: [
      currentUserProvider.overrideWith((_) => null),
      currentUserIdProvider.overrideWithValue('owner-1'),
      profileProvider.overrideWith(
        (_) => Profile(
          id: 'owner-1',
          fullName: employeeName,
          email: 'owner@example.test',
          createdAt: DateTime(2026),
        ),
      ),
      settingsProvider.overrideWith(_FakeSettingsNotifier.new),
      branchesProvider.overrideWith(() => branchesNotifier),
      storeAccessProvider.overrideWith(() => _FakeAccessNotifier(role)),
      deviceTokenProvider.overrideWith((_) => null),
      isOfflineProvider.overrideWithValue(offline),
      hasEmailMembersProvider.overrideWithValue(false),
      cashRegisterStatusProvider.overrideWithValue(
        const CashRegisterStatus(CashRegisterMode.open),
      ),
      productsProvider.overrideWith(_FakeProductsNotifier.new),
      activeShiftProvider.overrideWith(_FakeActiveShiftNotifier.new),
      shiftHistoryProvider.overrideWith(_FakeShiftHistoryNotifier.new),
      authorizedRegistersProvider.overrideWith((_) => const []),
      dailySalesProvider.overrideWith((_) => const []),
      recentTransactionsProvider.overrideWith((_) => const []),
      todayStatsProvider.overrideWith((_) => const {'count': 0, 'total': 0}),
      todaySummaryProvider.overrideWithValue(
        AsyncError(StateError('Ringkasan tidak tersedia'), StackTrace.empty),
      ),
      reportDataProvider.overrideWith((_) => FinancialReport.fromJson({})),
      financialReportServiceProvider.overrideWithValue(
        financialService ?? _FinancialService(),
      ),
      appAccessProvider.overrideWith((_) => AppAccessState.ready),
      businessOverviewRepositoryProvider.overrideWithValue(overviewRepo),
      activityLogRepositoryProvider.overrideWithValue(activityRepo),
      teamListProvider.overrideWith(() => _FakeTeamNotifier(team)),
    ],
  );
  final router = container.read(routerProvider);
  addTearDown(router.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        theme: AppTheme.lightTheme,
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (container, router, branchesNotifier, activityRepo);
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  testWidgets(
    'Pemilik melihat KPI, tren negatif, checklist, dan 5 log aktivitas',
    (tester) async {
      final (container, router, _, activityRepo) = await _pumpRouter(
        tester,
        overview: _sampleOverview(negativeDay: true),
      );

      expect(router.routeInformationProvider.value.uri.path, '/business');
      expect(find.byType(BusinessOverviewScreen), findsOneWidget);
      expect(find.text('Rp 1.250.000'), findsOneWidget);
      expect(find.text('18'), findsOneWidget);
      expect(find.text('2 pembatalan (Rp 75.000)'), findsOneWidget);
      expect(find.text('1 laci lama belum tutup'), findsOneWidget);
      expect(find.text('3 produk'), findsOneWidget);
      expect(find.text('Jadikan perangkat ini kasir outlet'), findsOneWidget);
      expect(find.text('Daftar Outlet (2)'), findsOneWidget);
      expect(find.text('Cabang Utama'), findsOneWidget);
      expect(find.text('Cabang Barat'), findsOneWidget);
      expect(activityRepo.lastLimit, 5);
      expect(find.textContaining('Budi buka kasir di'), findsNWidgets(5));
      expect(
        tester.widget<LineChart>(find.byType(LineChart)).data.minY,
        lessThan(0),
      );
      expect(tester.takeException(), isNull);
      expect(container.read(workspaceProvider), OwnerWorkspace.pusat);
    },
  );

  testWidgets(
    'Filter KPI dan tren memakai tanggal server Jakarta dan ember kalender',
    (tester) async {
      final service = _FinancialService();
      await _pumpRouter(tester, financialService: service);
      const scope = ReportScope.organization;
      expect(
        service.calls,
        containsAll([
          ('2026-12-01', '2026-12-01', scope, null),
          ('2026-11-25', '2026-12-01', scope, null),
        ]),
      );
      final kpi = find.byKey(const ValueKey('business-kpi-period'));
      await tester.tap(kpi);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mingguan').last);
      await tester.pumpAndSettle();
      expect(service.calls.last, ('2026-11-30', '2026-12-01', scope, null));

      final trend = find.byKey(const ValueKey('business-trend-period'));
      await tester.ensureVisible(trend);
      await tester.pumpAndSettle();
      await tester.tap(trend);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mingguan').last);
      await tester.pumpAndSettle();
      expect(service.calls.last, ('2026-10-12', '2026-12-01', scope, null));
      final chart = find.byType(LineChart);
      List<double> values() => tester
          .widget<LineChart>(chart)
          .data
          .lineBarsData
          .single
          .spots
          .map((s) => s.y)
          .toList();
      expect(values().length, 8);
      expect(values().sublist(6), [550, 700]);

      await tester.tap(trend);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bulanan').last);
      await tester.pumpAndSettle();
      expect(service.calls.last, ('2026-07-01', '2026-12-01', scope, null));
      expect(values().length, 6);
      expect(values().sublist(4), [750, 500]);

      final seeAll = find.widgetWithText(TextButton, 'Lihat semua');
      await tester.ensureVisible(seeAll);
      await tester.pumpAndSettle();
      await tester.tap(seeAll);
      await tester.pumpAndSettle();
      expect(find.text('Log Aktivitas'), findsWidgets);
    },
  );

  testWidgets(
    'Masuk outlet memindahkan cabang aktif & ruang kerja; header Ringkasan Usaha kembali tanpa reset cabang (K45)',
    (tester) async {
      final (container, router, branchesNotifier, _) = await _pumpRouter(
        tester,
      );

      final secondEnter = find
          .widgetWithText(FilledButton, 'Masuk outlet')
          .last;
      await tester.scrollUntilVisible(
        secondEnter,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(secondEnter);
      await tester.pumpAndSettle();

      // U4 (F1-3a): dialog konfirmasi sebelum masuk outlet.
      expect(find.text('Masuk ke outlet Cabang Barat?'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.widgetWithText(FilledButton, 'Masuk outlet'),
        ),
      );
      await tester.pumpAndSettle();

      expect(branchesNotifier.switchedTo, ['outlet-b']);
      expect(container.read(workspaceProvider), OwnerWorkspace.outlet);
      expect(router.routeInformationProvider.value.uri.path, '/dashboard');
      expect(find.text('Outlet Cabang Barat · $employeeName'), findsOneWidget);

      // U4 (F1-3b): tombol kembali ada di pita outlet permanen, bukan di header.
      final backToPusat = find.widgetWithText(
        FilledButton,
        'Kembali ke Ringkasan Usaha',
      );
      expect(backToPusat, findsOneWidget);
      await tester.tap(backToPusat);
      await tester.pumpAndSettle();

      expect(container.read(workspaceProvider), OwnerWorkspace.pusat);
      expect(router.routeInformationProvider.value.uri.path, '/business');
      final activeId = container
          .read(branchesProvider)
          .asData
          ?.value
          .firstWhere((b) => b.isCurrent)
          .id;
      expect(activeId, 'outlet-b');
    },
  );

  testWidgets('Manajer ditolak dari /business dan diarahkan ke /dashboard', (
    tester,
  ) async {
    final (_, router, _, _) = await _pumpRouter(
      tester,
      role: StoreRole.manager,
    );
    expect(router.routeInformationProvider.value.uri.path, '/dashboard');

    router.go('/business');
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/dashboard');
  });

  testWidgets(
    'Keadaan offline, kosong, dan galat Ringkasan Usaha ditangani rapi',
    (tester) async {
      await _pumpRouter(
        tester,
        offline: true,
        overview: BusinessOverview(
          generatedAt: DateTime.utc(2026, 12, 1),
          days: 7,
          totals: BusinessOverviewTotals.empty,
          stores: const [],
        ),
      );
      expect(
        find.text('Sedang offline. Ringkasan terbaru butuh koneksi internet.'),
        findsOneWidget,
      );
      expect(
        find.text('Belum ada outlet aktif yang dapat ditampilkan.'),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox());
      await _pumpRouter(tester, overviewError: StateError('gangguan jaringan'));
      expect(find.text('Coba lagi'), findsOneWidget);
    },
  );

  test(
    'R2.e scope Laporan mengikuti workspace Pemilik (pusat -> organisasi, outlet -> cabang aktif)',
    () async {
      final container = ProviderContainer.test(
        overrides: [...mainNavigationOverrides()],
      );
      await container.read(storeAccessProvider.future);
      expect(container.read(effectiveWorkspaceProvider), OwnerWorkspace.pusat);
      expect(
        container.read(reportFilterProvider).scope,
        ReportScope.organization,
      );

      container.read(workspaceProvider.notifier).enterOutlet();
      expect(container.read(effectiveWorkspaceProvider), OwnerWorkspace.outlet);
      expect(container.read(reportFilterProvider).scope, ReportScope.store);
    },
  );
}
