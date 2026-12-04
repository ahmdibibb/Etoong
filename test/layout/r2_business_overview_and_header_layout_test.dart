import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/activity_log/models/activity_log_entry.dart';
import 'package:etoong/features/activity_log/providers/activity_log_provider.dart';
import 'package:etoong/features/activity_log/repositories/activity_log_repository.dart';
import 'package:etoong/features/business_overview/models/business_overview.dart';
import 'package:etoong/features/business_overview/providers/business_overview_provider.dart';
import 'package:etoong/features/business_overview/repositories/business_overview_repository.dart';
import 'package:etoong/features/business_overview/screens/business_overview_screen.dart';
import 'package:etoong/features/employees/models/team_member.dart';
import 'package:etoong/features/employees/providers/team_providers.dart';
import 'package:etoong/models/financial_report.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/workspace_provider.dart';
import 'package:etoong/widgets/branch_employee_header.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../support/main_navigation_fixtures.dart';

const _viewports = [
  Size(360, 800),
  Size(393, 851),
  Size(1024, 720),
  Size(1280, 800),
];

class _OverviewRepo extends BusinessOverviewRepository {
  _OverviewRepo(this.outlets);

  final int outlets;

  @override
  Future<BusinessOverview> fetchOverview({int days = 7}) async {
    final today = DateTime(2026, 12, 1);
    return BusinessOverview(
      generatedAt: DateTime.utc(2026, 12, 1, 9, 0),
      days: days,
      totals: const BusinessOverviewTotals(
        netSalesToday: 3450000,
        transactionCountToday: 42,
        voidedCountToday: 1,
        voidedAmountToday: 25000,
        netSalesRange: 18500000,
        openShiftCount: 2,
        staleOpenShiftCount: 1,
        lowStockCount: 5,
      ),
      stores: [
        for (var i = 0; i < outlets; i++)
          BusinessOverviewStore(
            storeId: 'outlet-$i',
            name: '$outletName $i',
            netSalesToday: 1725000,
            transactionCountToday: 21,
            voidedCountToday: 1,
            voidedAmountToday: 25000,
            netSalesRange: 9250000,
            daily: [
              for (var i = 6; i >= 0; i--)
                BusinessOverviewDay(
                  date: today.subtract(Duration(days: i)),
                  netSales: (7 - i) * 200000,
                ),
            ],
            openShiftCount: 1,
            staleOpenShiftCount: i == 0 ? 1 : 0,
            lowStockCount: 2,
          ),
      ],
    );
  }
}

class _ActivityRepo extends ActivityLogRepository {
  @override
  Future<List<ActivityLogEntry>> fetchActivityLog({
    List<String>? storeIds,
    String? actorId,
    List<String>? actions,
    List<String>? excludeActions,
    DateTime? beforeCreatedAt,
    String? beforeId,
    int limit = 50,
  }) async => [
    ActivityLogEntry(
      id: 'act-1',
      storeId: 'outlet',
      storeName: outletName,
      actorId: 'emp-1',
      actorName: employeeName,
      action: 'shift.opened',
      createdAt: DateTime.utc(2026, 12, 1, 8, 30),
    ),
  ];
}

class _TeamNotifier extends TeamListNotifier {
  @override
  Future<List<TeamMember>> build() async => const [];
}

void _expectTarget(WidgetTester tester, Finder finder) {
  final size = tester.getSize(finder);
  expect(size.width, greaterThanOrEqualTo(48), reason: 'width $finder');
  expect(size.height, greaterThanOrEqualTo(48), reason: 'height $finder');
}

Future<void> _pumpOverview(
  WidgetTester tester,
  Size size,
  double scale,
  int outlets,
) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        ...mainNavigationOverrides(role: StoreRole.owner),
        currentUserIdProvider.overrideWithValue('owner-1'),
        businessOverviewRepositoryProvider.overrideWithValue(
          _OverviewRepo(outlets),
        ),
        businessFinancialReportProvider.overrideWith(
          (_, _) async => FinancialReport.fromJson({
            'totals': {'net_sales': 12345000, 'transaction_count': 78},
            'daily': [
              {'date': '2026-12-01', 'net_sales': 12345000},
              {'date': '2026-11-30', 'net_sales': -45000},
            ],
          }),
        ),
        activityLogRepositoryProvider.overrideWithValue(_ActivityRepo()),
        teamListProvider.overrideWith(_TeamNotifier.new),
      ],
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: const Material(
          child: Column(
            children: [
              BranchEmployeeHeader(),
              Expanded(child: BusinessOverviewScreen()),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  for (final size in _viewports) {
    for (final scale in [1.0, 1.3, 1.5, 2.0]) {
      for (final outlets in [2, 7]) {
        testWidgets(
          'Ringkasan Usaha $outlets outlet ${size.width}x${size.height} x $scale',
          (tester) async {
            await _pumpOverview(tester, size, scale, outlets);
            if (size.shortestSide < 600) {
              _expectTarget(tester, find.byTooltip('Buka menu'));
            } else {
              expect(find.byTooltip('Buka menu'), findsNothing);
            }
            _expectTarget(tester, find.byTooltip('Muat ulang'));
            _expectTarget(tester, find.byTooltip('Kunci layar'));

            final scrollable = find.byType(Scrollable).first;
            final makeCashier = find.widgetWithText(
              TextButton,
              'Jadikan perangkat ini kasir outlet',
            );
            await tester.scrollUntilVisible(
              makeCashier,
              180,
              scrollable: scrollable,
            );
            await tester.pumpAndSettle();
            _expectTarget(tester, makeCashier);

            final buttons = find.widgetWithText(FilledButton, 'Masuk outlet');
            final enterOutlet = buttons.first;
            await tester.scrollUntilVisible(
              enterOutlet,
              180,
              scrollable: scrollable,
            );
            await tester.pumpAndSettle();
            final byRow = <double, int>{};
            for (final i in Iterable<int>.generate(outlets)) {
              final label = find.text('$outletName $i');
              final top = tester.getTopLeft(label).dy;
              byRow[top] = (byRow[top] ?? 0) + 1;
              _expectTarget(tester, buttons.at(i));
            }
            final columns = size.shortestSide >= 600
                ? 3
                : scale >= 1.5
                ? 1
                : 2;
            expect(byRow.values.first, outlets < columns ? outlets : columns);
            final picker = find.byKey(const ValueKey('business-trend-period'));
            _expectTarget(tester, picker);
            if (size.shortestSide >= 600) {
              await tester.ensureVisible(picker);
              await tester.pumpAndSettle();
              for (final period in ['Mingguan', 'Bulanan']) {
                final segment = find.descendant(
                  of: picker,
                  matching: find.text(period),
                );
                await tester.tap(segment);
                await tester.pumpAndSettle();
              }
            }
            final seeAll = find.widgetWithText(TextButton, 'Lihat semua');
            await tester.ensureVisible(seeAll);
            await tester.pumpAndSettle();
            _expectTarget(tester, seeAll);
          },
        );
      }

      testWidgets(
        'Header Outlet Pemilik tanpa overflow ${size.width}x${size.height} x $scale',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);

          final container = ProviderContainer.test(
            overrides: [...mainNavigationOverrides(role: StoreRole.owner)],
          );
          container.read(workspaceProvider.notifier).enterOutlet();

          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: MaterialApp(
                theme: AppTheme.lightTheme,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!,
                ),
                home: const Scaffold(
                  body: Column(
                    children: [BranchEmployeeHeader(), SizedBox(height: 16)],
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          // U4 (F1-3b): tombol Ringkasan Usaha dipindah ke pita outlet.
          expect(
            find.widgetWithText(TextButton, 'Ringkasan Usaha'),
            findsNothing,
          );
          expect(find.textContaining('Outlet $outletName'), findsOneWidget);
          _expectTarget(tester, find.byTooltip('Kunci layar'));
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
