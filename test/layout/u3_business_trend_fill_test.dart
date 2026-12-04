import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/activity_log/models/activity_log_entry.dart';
import 'package:etoong/features/business_overview/models/business_overview.dart';
import 'package:etoong/features/business_overview/providers/business_overview_provider.dart';
import 'package:etoong/features/business_overview/screens/business_overview_screen.dart';
import 'package:etoong/models/financial_report.dart';
import 'package:etoong/models/transaction.dart';
import 'package:etoong/providers/transaction_provider.dart';
import 'package:etoong/providers/workspace_provider.dart';
import 'package:etoong/screens/dashboard/dashboard_screen.dart';
import 'package:etoong/screens/dashboard/widgets/tablet_weekly_sales_chart_card.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../support/main_navigation_fixtures.dart';

final _day = DateTime.utc(2026, 12, 1, 9);
const _sizes = [Size(360, 800), Size(1024, 720), Size(1280, 800)];

Finder _card(WidgetTester tester, String title) {
  final widget = tester
      .element(find.text(title))
      .findAncestorWidgetOfExactType<Container>()!;
  return find.byWidget(widget);
}

void _checkTarget(WidgetTester tester, Finder target) {
  final size = tester.getSize(target);
  expect(size.width, greaterThanOrEqualTo(48));
  expect(size.height, greaterThanOrEqualTo(48));
}

Future<void> _pump(
  WidgetTester tester,
  Size size,
  double scale, {
  String? outletRole,
  int logLength = 5,
  bool hasSales = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final providers = ProviderContainer.test(
    retry: (_, _) => null,
    overrides: [
      ...mainNavigationOverrides(
        role: outletRole ?? StoreRole.owner,
        fakeSales: outletRole == null,
      ),
      businessOverviewProvider.overrideWith(
        (_) => BusinessOverview(
          generatedAt: _day,
          days: 7,
          totals: BusinessOverviewTotals.empty,
          stores: const [],
        ),
      ),
      businessFinancialReportProvider.overrideWith(
        (_, _) => FinancialReport.fromJson({
          'totals': {'net_sales': hasSales ? 40000 : 0},
          'daily': [
            if (hasSales) {'date': '2026-12-01', 'net_sales': 40000},
          ],
        }),
      ),
      businessActivityPreviewProvider.overrideWith(
        (_) => [
          for (int i = 0; i < logLength; i++)
            ActivityLogEntry(
              id: 'a$i',
              storeId: 'store',
              storeName: 'Outlet Pasar Baru Pintu Selatan',
              actorName: 'Kasir shift pagi cabang Pasar Baru Pintu Selatan',
              action: 'shift.opened',
              createdAt: _day,
            ),
        ],
      ),
      if (outletRole != null) ...[
        dailySalesProvider.overrideWith(
          (_) => [
            for (int i = 6; i >= 0; i--)
              {
                'date': _day.subtract(Duration(days: i)).toIso8601String(),
                'total': 10000,
              },
          ],
        ),
        recentTransactionsProvider.overrideWith(
          (_) => [
            for (int i = 0; i < 4; i++)
              Transaction(
                id: 't$i',
                invoiceNumber: 'KASIR-PASAR-BARU-00$i',
                totalAmount: 100000,
                paymentMethod: 'Tunai',
                createdAt: _day,
              ),
          ],
        ),
      ],
    ],
  );
  if (outletRole == StoreRole.owner) {
    providers.read(workspaceProvider.notifier).enterOutlet();
  }
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: providers,
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: outletRole == null
            ? const BusinessOverviewScreen()
            : const DashboardScreen(),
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

  for (final size in _sizes) {
    for (final scale in [1.0, 1.5, 2.0]) {
      final sideBySide = size.width >= 700 && scale < 1.5;
      testWidgets('Pusat $size × $scale', (tester) async {
        await _pump(tester, size, scale);
        final trend = _card(tester, 'Tren Penjualan Bersih');
        final activity = _card(tester, 'Log aktivitas terbaru');
        final height = tester.getSize(find.byType(LineChart)).height;
        if (sideBySide) {
          expect(
            tester.getBottomLeft(trend).dy,
            closeTo(tester.getBottomLeft(activity).dy, 1),
          );
          expect(height, greaterThan(160));
        } else {
          expect(
            tester.getTopLeft(activity).dy,
            greaterThan(tester.getBottomLeft(trend).dy),
          );
          expect(height, 160);
        }
        _checkTarget(
          tester,
          find.byKey(const ValueKey('business-trend-period')),
        );
        _checkTarget(tester, find.widgetWithText(TextButton, 'Lihat semua'));
        expect(tester.takeException(), isNull);
      });
      for (final role in [StoreRole.owner, StoreRole.manager]) {
        testWidgets('Beranda $role $size × $scale', (tester) async {
          await _pump(tester, size, scale, outletRole: role);
          if (size.width >= 1024) {
            final trend = _card(tester, 'Tren Penjualan Bersih Mingguan');
            final activity = _card(tester, 'Transaksi Terbaru');
            final height = tester.getSize(find.byType(LineChart)).height;
            if (sideBySide) {
              expect(
                tester.getBottomLeft(trend).dy,
                closeTo(tester.getBottomLeft(activity).dy, 1),
              );
              expect(height, greaterThan(180));
            } else {
              expect(
                tester.getTopLeft(activity).dy,
                greaterThan(tester.getBottomLeft(trend).dy),
              );
              expect(height, 180);
            }
          } else {
            expect(find.byType(TabletWeeklySalesChartCard), findsNothing);
            expect(find.byType(BarChart), findsNothing);
            expect(find.byTooltip('Buka menu'), findsOneWidget);
            _checkTarget(tester, find.byTooltip('Buka menu'));
          }
          expect(tester.takeException(), isNull);
        });
      }
    }
  }

  testWidgets('Log pendek ikut tinggi tren tanpa memperkecil grafik', (
    tester,
  ) async {
    await _pump(tester, _sizes.last, 1, logLength: 0);
    expect(
      tester.getBottomLeft(_card(tester, 'Tren Penjualan Bersih')).dy,
      closeTo(
        tester.getBottomLeft(_card(tester, 'Log aktivitas terbaru')).dy,
        1,
      ),
    );
    expect(tester.getSize(find.byType(LineChart)).height, 160);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Keadaan kosong bertahan saat log lebih tinggi', (tester) async {
    await _pump(tester, _sizes.last, 1, hasSales: false);
    expect(
      find.text('Tidak ada penjualan bersih pada periode ini.'),
      findsOneWidget,
    );
    expect(find.byType(LineChart), findsNothing);
    expect(
      tester.getBottomLeft(_card(tester, 'Tren Penjualan Bersih')).dy,
      closeTo(
        tester.getBottomLeft(_card(tester, 'Log aktivitas terbaru')).dy,
        1,
      ),
    );
    expect(tester.takeException(), isNull);
  });
}
