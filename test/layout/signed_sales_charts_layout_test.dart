import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/cash_shift/providers/cash_register_status_provider.dart';
import 'package:etoong/features/rekap_kas/providers/rekap_kas_providers.dart';
import 'package:etoong/models/financial_report.dart';
import 'package:etoong/providers/product_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/transaction_provider.dart';
import 'package:etoong/screens/dashboard/widgets/revenue_chart_section.dart';
import 'package:etoong/screens/dashboard/widgets/stats_section.dart';
import 'package:etoong/screens/dashboard/widgets/tablet_metrics_row.dart';
import 'package:etoong/screens/dashboard/widgets/tablet_weekly_sales_chart_card.dart';
import 'package:etoong/screens/reports/widgets/report_revenue_chart.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';

const _totals = [50000, 20000, -75000, 40000, 50000, 35000, 20000];

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });
  for (final size in [
    const Size(360, 800),
    const Size(1024, 720),
    const Size(1280, 800),
  ]) {
    for (final scale in [1.0, 1.5, 2.0]) {
      testWidgets('Grafik dan kartu penjualan bertanda $size × $scale', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.reset);
        final rows = [
          for (final (i, total) in _totals.indexed)
            {'date': '2026-11-${20 + i}', 'total': total},
        ];
        final report = FinancialReport.fromJson({
          'meta': {'days': 7},
          'totals': {'net_sales': 140000},
          'daily': [
            for (final row in rows)
              {
                'date': row['date'],
                'net_sales': row['total'],
                'expenses': 10000,
              },
          ],
        });
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              todayStatsProvider.overrideWith(
                (_) async => {
                  'count': 0,
                  'total': -75000,
                  'gross': -80000,
                  'tax': -5000,
                  'voidedCount': 2,
                  'voidedAmount': 80000,
                },
              ),
              productCountProvider.overrideWithValue(const AsyncData(1)),
              dailySalesProvider.overrideWith((_) async => rows),
              // Kasir pada kartu HP hanya tautan navigasi, bukan status laci.
              canProvider(Perm.posSell).overrideWithValue(false),
              cashRegisterStatusProvider.overrideWithValue(
                const CashRegisterStatus(CashRegisterMode.closed),
              ),
              todaySummaryProvider.overrideWithValue(
                AsyncError(StateError('Offline'), StackTrace.empty),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: Scaffold(
                body: SingleChildScrollView(
                  child: Column(
                    children: [
                      const StatsSection(),
                      const TabletMetricsRow(),
                      const RevenueChartSection(),
                      const TabletWeeklySalesChartCard(),
                      ReportRevenueChart(report: report),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text('Termasuk pembatalan Rp 80.000 (2 transaksi)'),
          findsNWidgets(2),
        );
        expect(find.text('-Rp 75.000'), findsAtLeastNWidgets(2));
        expect(find.text('Rp 20.000/hari'), findsOneWidget);
        expect(find.text('Pemasukan (penjualan bersih)'), findsOneWidget);
        expect(find.text('Pengeluaran'), findsOneWidget);
        final reportChart = tester.widget<LineChart>(
          find.descendant(
            of: find.byType(ReportRevenueChart),
            matching: find.byType(LineChart),
          ),
        );
        final [income, expenses] = reportChart.data.lineBarsData;
        expect(income.color, const Color(0xFF166534));
        expect(expenses.color, AppColors.onErrorSurface);
        expect(expenses.dashArray, isNotEmpty);
        expect(expenses.spots.every((spot) => spot.y == 10000), isTrue);
        for (final line in tester.widgetList<LineChart>(
          find.byType(LineChart),
        )) {
          final data = line.data;
          final series = data.lineBarsData.first;
          expect(data.minY, lessThan(-75000));
          expect(data.maxY, greaterThan(50000));
          expect(data.extraLinesData.horizontalLines.single.y, 0);
          expect(series.isCurved, isFalse);
          for (final spot in series.spots) {
            expect(spot.x, allOf(greaterThan(data.minX), lessThan(data.maxX)));
            expect(spot.y, allOf(greaterThan(data.minY), lessThan(data.maxY)));
          }
          final touch = LineBarSpot(series, 0, series.spots[2]);
          final tooltip = data.lineTouchData.touchTooltipData.getTooltipItems([
            touch,
          ]).single;
          expect(tooltip?.text, endsWith('-Rp 75.000'));
        }
        final data = tester.widget<BarChart>(find.byType(BarChart)).data;
        expect(data.minY, lessThan(-75000));
        expect(data.maxY, greaterThan(50000));
        expect(data.extraLinesData.horizontalLines.single.y, 0);
        final negative = data.barGroups[2].barRods.single;
        expect(negative.fromY, 0);
        expect(negative.toY, -75000);
        expect(
          negative.color,
          isNot(data.barGroups.first.barRods.single.color),
        );
        final tooltip = data.barTouchData.touchTooltipData.getTooltipItem(
          data.barGroups[2],
          2,
          negative,
          0,
        );
        expect(tooltip?.text, '-Rp 75.000');
        expect(find.textContaining(RegExp(r'^-Rp ')), findsAtLeastNWidgets(5));
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final totals in [
    [-75000, 75000],
    [-75000],
    [0, 0],
  ]) {
    testWidgets('Kartu grafik tablet: total harian $totals', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dailySalesProvider.overrideWith(
              (_) async => [
                for (final (index, total) in totals.indexed)
                  {'date': '2026-12-0${index + 1}', 'total': total},
              ],
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(body: TabletWeeklySalesChartCard()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final chart = find.byType(BarChart);
      expect(
        chart,
        totals.every((total) => total == 0) ? findsNothing : findsOneWidget,
      );
      if (totals.length == 1) {
        expect(tester.widget<BarChart>(chart).data.maxY, greaterThan(0));
      }
    });
  }
}
