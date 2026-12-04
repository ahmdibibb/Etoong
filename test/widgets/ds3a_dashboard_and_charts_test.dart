import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/cash_shift/models/cash_shift.dart';
import 'package:etoong/features/cash_shift/providers/cash_register_status_provider.dart';
import 'package:etoong/features/cash_shift/providers/cash_shift_providers.dart';
import 'package:etoong/models/financial_report.dart';
import 'package:etoong/providers/register_provider.dart';
import 'package:etoong/providers/transaction_provider.dart';
import 'package:etoong/screens/dashboard/dashboard_screen.dart';
import 'package:etoong/screens/dashboard/widgets/revenue_chart_section.dart';
import 'package:etoong/screens/dashboard/widgets/tablet_dashboard_header.dart';
import 'package:etoong/screens/dashboard/widgets/tablet_low_stock_card.dart';
import 'package:etoong/screens/dashboard/widgets/tablet_metrics_row.dart';
import 'package:etoong/screens/dashboard/widgets/tablet_payment_methods_card.dart';
import 'package:etoong/screens/dashboard/widgets/tablet_recent_transactions_card.dart';
import 'package:etoong/screens/dashboard/widgets/tablet_weekly_sales_chart_card.dart';
import 'package:etoong/screens/dashboard/widgets/tablet_welcome_banner.dart';
import 'package:etoong/screens/reports/widgets/report_revenue_chart.dart';
import 'package:etoong/widgets/app_badge.dart';
import 'package:etoong/widgets/app_kpi_strip.dart';
import 'package:etoong/widgets/charts/app_line_chart.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../support/main_navigation_fixtures.dart';

class _NullActiveShift extends ActiveShiftNotifier {
  @override
  Future<CashShift?> build() async => null;
}

double _contrastRatio(Color a, Color b) {
  double lum(Color c) => c.computeLuminance();
  final l1 = lum(a);
  final l2 = lum(b);
  final hi = l1 > l2 ? l1 : l2;
  final lo = l1 > l2 ? l2 : l1;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  List<Map<String, dynamic>> sampleSales() => [
    for (var i = 0; i < 7; i++)
      {'date': '2026-12-0${i + 1}', 'total': (i + 1) * 50000},
  ];

  group('DS-3a AppLineChart', () {
    testWidgets('1 seri memakai kurva #2563EB, gradasi area, dot 4dp, tanpa legenda', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(393, 851);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Scaffold(
            body: AppLineChart(
              series: [
                AppLineChartSeries(
                  label: 'Penjualan',
                  values: [10000, 50000, 150000],
                ),
              ],
              xLabels: ['Sen', 'Sel', 'Rab'],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final line = tester.widget<LineChart>(find.byType(LineChart));
      final bar = line.data.lineBarsData.single;
      expect(bar.isCurved, isTrue);
      expect(bar.preventCurveOverShooting, isTrue);
      expect(bar.barWidth, 2.5);
      expect(bar.color, AppColors.accent);
      expect(bar.belowBarData.show, isTrue);
      expect(bar.belowBarData.gradient, isNotNull);
      expect(line.data.gridData.drawVerticalLine, isFalse);
      expect(line.data.extraLinesData.horizontalLines, isEmpty);

      final dot =
          bar.dotData.getDotPainter(bar.spots.first, 0, bar, 0)
              as FlDotCirclePainter;
      expect(dot.radius, 4);
      expect(dot.color, AppColors.surface);
      expect(dot.strokeWidth, 2);
      expect(dot.strokeColor, AppColors.accent);

      // Tooltip latar #1A2B48, teks putih tnum.
      expect(
        line.data.lineTouchData.touchTooltipData.getTooltipColor(
          LineBarSpot(bar, 0, bar.spots[2]),
        ),
        AppColors.primary,
      );
      final tip = line.data.lineTouchData.touchTooltipData.getTooltipItems([
        LineBarSpot(bar, 0, bar.spots[2]),
      ]).single;
      expect(tip?.textStyle.color, AppColors.onPrimary);
      expect(
        tip?.textStyle.fontFeatures,
        contains(const FontFeature.tabularFigures()),
      );
      expect(tip?.text, endsWith('Rp 150.000'));

      // Sumbu kiri ringkas rb/jt dan tabel tersembunyi di HP.
      expect(find.byType(Table), findsNothing);
      expect(find.text('Penjualan'), findsNothing);
    });

    testWidgets('2 seri memakai #2563EB & #D97706, tanpa area, dengan legenda', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(393, 851);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Scaffold(
            body: AppLineChart(
              series: [
                AppLineChartSeries(label: 'Pemasukan', values: [100000, 200000]),
                AppLineChartSeries(label: 'Pengeluaran', values: [40000, 60000]),
              ],
              xLabels: ['H1', 'H2'],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final line = tester.widget<LineChart>(find.byType(LineChart));
      expect(line.data.lineBarsData.length, 2);
      expect(line.data.lineBarsData[0].color, AppColors.accent);
      expect(line.data.lineBarsData[1].color, AppColors.chartSeries2);
      expect(line.data.lineBarsData[0].belowBarData.show, isFalse);
      expect(line.data.lineBarsData[1].belowBarData.show, isFalse);
      expect(find.text('Pemasukan'), findsOneWidget);
      expect(find.text('Pengeluaran'), findsOneWidget);
    });

    testWidgets('nilai negatif memakai titik #DC2626 dan garis nol tegas', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Scaffold(
            body: AppLineChart(
              series: [
                AppLineChartSeries(
                  label: 'Laba',
                  values: [50000, -75000, 25000],
                ),
              ],
              xLabels: ['H1', 'H2', 'H3'],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final line = tester.widget<LineChart>(find.byType(LineChart));
      final bar = line.data.lineBarsData.single;
      expect(line.data.extraLinesData.horizontalLines.single.y, 0);
      final negDot =
          bar.dotData.getDotPainter(bar.spots[1], 0, bar, 1)
              as FlDotCirclePainter;
      expect(negDot.color, AppColors.error);
      expect(negDot.strokeColor, AppColors.error);
      final posDot =
          bar.dotData.getDotPainter(bar.spots[0], 0, bar, 0)
              as FlDotCirclePainter;
      expect(posDot.color, AppColors.surface);
      expect(posDot.strokeColor, AppColors.accent);
    });

    testWidgets('edge cases: semua nol, satu titik, kosong aman tanpa galat', (
      tester,
    ) async {
      // Semua nol.
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Scaffold(
            body: AppLineChart(
              series: [
                AppLineChartSeries(label: 'Penjualan', values: [0, 0, 0]),
              ],
              xLabels: ['Sen', 'Sel', 'Rab'],
            ),
          ),
        ),
      );
      expect(find.byType(LineChart), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Satu titik.
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Scaffold(
            body: AppLineChart(
              series: [
                AppLineChartSeries(label: 'Penjualan', values: [45000]),
              ],
              xLabels: ['Sen'],
            ),
          ),
        ),
      );
      expect(find.byType(LineChart), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Kosong.
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Scaffold(
            body: AppLineChart(series: [], xLabels: []),
          ),
        ),
      );
      expect(find.byType(LineChart), findsNothing);
      expect(find.text('Tidak ada data untuk digrafikkan'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tabel nilai tampil di tablet >= 900 dgn <= 12 titik, hilang > 12 titik & di HP', (
      tester,
    ) async {
      // Tablet >= 900 dengan 7 titik -> tabel tampil + scroll horizontal + tnum.
      tester.view.physicalSize = const Size(1024, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: AppLineChart(
              series: const [
                AppLineChartSeries(
                  label: 'Penjualan',
                  values: [10000, 20000, 30000, 40000, 50000, 60000, 70000],
                ),
              ],
              xLabels: const ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'],
            ),
          ),
        ),
      );
      expect(find.byType(Table), findsOneWidget);
      expect(find.text('70 rb'), findsWidgets);
      final tableValue = tester.widget<Text>(find.text('10 rb').last);
      expect(
        tableValue.style?.fontFeatures,
        contains(const FontFeature.tabularFigures()),
      );

      // Tablet >= 900 dengan 13 titik -> tabel disembunyikan otomatis.
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: AppLineChart(
              series: [
                AppLineChartSeries(
                  label: 'Penjualan',
                  values: List<double>.filled(13, 10000),
                ),
              ],
              xLabels: [for (var i = 1; i <= 13; i++) '$i'],
            ),
          ),
        ),
      );
      expect(find.byType(Table), findsNothing);

      // HP 393x851 dengan 7 titik -> tabel tidak tampil.
      tester.view.physicalSize = const Size(393, 851);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: AppLineChart(
              series: const [
                AppLineChartSeries(
                  label: 'Penjualan',
                  values: [10000, 20000, 30000, 40000, 50000, 60000, 70000],
                ),
              ],
              xLabels: const ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'],
            ),
          ),
        ),
      );
      expect(find.byType(Table), findsNothing);
    });

    testWidgets('AppLineChart expand: true mengisi tinggi induk', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Scaffold(
            body: SizedBox(
              width: 500,
              height: 360,
              child: Column(
                children: [
                  Expanded(
                    child: AppLineChart(
                      series: [
                        AppLineChartSeries(
                          label: 'Penjualan',
                          values: [10000, 20000],
                        ),
                      ],
                      xLabels: ['H1', 'H2'],
                      minHeight: 160,
                      expand: true,
                      showValueTable: false,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      expect(tester.getSize(find.byType(LineChart)).height, greaterThan(300));
    });
  });

  group('DS-3a grafik aplikasi memakai AppLineChart', () {
    testWidgets('TabletWeeklySalesChartCard memakai AppLineChart kurva #2563EB', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dailySalesProvider.overrideWith((_) async => sampleSales()),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const Scaffold(
              body: SizedBox(width: 720, child: TabletWeeklySalesChartCard()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(BarChart), findsNothing);
      expect(find.byType(AppLineChart), findsOneWidget);
      final line = tester.widget<LineChart>(find.byType(LineChart));
      final bar = line.data.lineBarsData.single;
      expect(bar.isCurved, isTrue);
      expect(bar.preventCurveOverShooting, isTrue);
      expect(bar.barWidth, 2.5);
      expect(bar.color, AppColors.accent);
      expect(bar.belowBarData.show, isTrue);
    });

    testWidgets('RevenueChartSection memakai AppLineChart kurva #2563EB & kartu radius 12', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dailySalesProvider.overrideWith((_) async => sampleSales()),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const Scaffold(
              body: SizedBox(width: 360, child: RevenueChartSection()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AppLineChart), findsOneWidget);
      final card = tester
          .widgetList<Container>(find.byType(Container))
          .firstWhere((c) {
            final d = c.decoration;
            return d is BoxDecoration &&
                d.borderRadius == BorderRadius.circular(AppTheme.radiusLg) &&
                d.boxShadow == null;
          });
      expect(card.decoration, isNotNull);
    });

    testWidgets('ReportRevenueChart memakai AppLineChart seri #2563EB & #D97706 + legenda', (
      tester,
    ) async {
      final report = FinancialReport.fromJson({
        'meta': {
          'start_date': '2026-12-01',
          'end_date': '2026-12-03',
          'days': 3,
        },
        'totals': {'net_sales': 300000, 'expenses': 120000},
        'daily': [
          {'date': '2026-12-01', 'net_sales': 100000, 'expenses': 30000},
          {'date': '2026-12-02', 'net_sales': 80000, 'expenses': 50000},
          {'date': '2026-12-03', 'net_sales': 120000, 'expenses': 40000},
        ],
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(body: ReportRevenueChart(report: report)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AppLineChart), findsOneWidget);
      final line = tester.widget<LineChart>(find.byType(LineChart));
      expect(line.data.lineBarsData.length, 2);
      expect(line.data.lineBarsData[0].color, AppColors.accent);
      expect(line.data.lineBarsData[1].color, AppColors.chartSeries2);
      expect(line.data.lineBarsData[0].belowBarData.show, isFalse);
      expect(line.data.lineBarsData[1].belowBarData.show, isFalse);
      expect(find.text('Pemasukan (penjualan bersih)'), findsOneWidget);
      expect(find.text('Pengeluaran'), findsOneWidget);
    });
  });

  group('DS-3a AppBadge & AppKpiStrip responsif', () {
    testWidgets('AppBadge lima nada memakai radius full dan kontras >= 4.5:1', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Scaffold(
            body: Wrap(
              children: [
                AppBadge(label: 'Sukses', tone: AppBadgeTone.success),
                AppBadge(label: 'Peringatan', tone: AppBadgeTone.warning),
                AppBadge(label: 'Galat', tone: AppBadgeTone.error),
                AppBadge(label: 'Info', tone: AppBadgeTone.info),
                AppBadge(label: 'Netral', tone: AppBadgeTone.neutral),
              ],
            ),
          ),
        ),
      );

      final pairs = [
        ('Sukses', AppColors.successSurface, AppColors.onSuccessSurface),
        ('Peringatan', AppColors.warningSurface, AppColors.onWarningSurface),
        ('Galat', AppColors.errorSurface, AppColors.onErrorSurface),
        ('Info', AppColors.infoSurface, AppColors.onInfoSurface),
        ('Netral', AppColors.surfaceMuted, AppColors.textSecondary),
      ];
      for (final (label, bg, fg) in pairs) {
        final text = tester.widget<Text>(find.text(label));
        expect(text.style?.color, fg);
        expect(text.style?.color, isNot(Colors.white));
        expect(_contrastRatio(fg, bg), greaterThanOrEqualTo(4.5));
        final container = tester.widget<Container>(
          find
              .ancestor(of: find.text(label), matching: find.byType(Container))
              .first,
        );
        final dec = container.decoration! as BoxDecoration;
        expect(dec.color, bg);
        expect(dec.borderRadius, BorderRadius.circular(AppTheme.radiusFull));
      }
    });

    for (final size in [
      const Size(360, 800),
      const Size(393, 851),
      const Size(1024, 720),
      const Size(1280, 800),
    ]) {
      for (final scale in [1.0, 1.3, 1.5, 2.0]) {
        testWidgets('AppKpiStrip 4 metrik $size skala $scale tanpa overflow', (
          tester,
        ) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);

          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.lightTheme,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: Scaffold(
                body: SingleChildScrollView(
                  child: Padding(
                    padding: EdgeInsets.all(size.width >= 600 ? 24 : 16),
                    child: const AppKpiStrip(
                      items: [
                        AppKpiItem(
                          label: 'Penjualan Bersih Hari Ini',
                          value: 'Rp 1.250.000',
                          subtitle: '12 pesanan',
                        ),
                        AppKpiItem(
                          label: 'Total Pengeluaran',
                          value: 'Rp 320.000',
                          subtitle: 'Operasional',
                        ),
                        AppKpiItem(
                          label: 'Kas di Laci',
                          value: 'Rp 980.000',
                          subtitle: 'Laci Utama',
                        ),
                        AppKpiItem(
                          label: 'Rata-rata Transaksi',
                          value: 'Rp 104.166',
                          subtitle: 'Per nota',
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          final val = tester.widget<Text>(find.text('Rp 1.250.000'));
          expect(
            val.style?.fontFeatures,
            contains(const FontFeature.tabularFigures()),
          );
          if (scale < 1.5) {
            expect(find.byType(VerticalDivider), findsAtLeastNWidgets(1));
          }
          if (size.width < 600 && scale >= 1.5) {
            expect(find.byType(VerticalDivider), findsNothing);
            expect(find.byType(Divider), findsNWidgets(3));
          }
        });
      }
    }
  });

  group('DS-3a Dashboard header, status tunggal, kartu flat, dan CTA navy', () {
    testWidgets(
      'TabletDashboardHeader tanpa avatar dan tanpa kolom pencarian pasif',
      (tester) async {
        tester.view.physicalSize = const Size(1024, 720);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          ProviderScope(
            overrides: mainNavigationOverrides(
              role: StoreRole.owner,
              userName: 'Ahmad Kasir',
            ),
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const Scaffold(body: TabletDashboardHeader()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(TextField), findsNothing);
        expect(find.text('AK'), findsNothing);
        expect(find.byIcon(Icons.print_rounded), findsOneWidget);
        expect(find.byIcon(Icons.notifications_none_rounded), findsOneWidget);
      },
    );

    testWidgets(
      'TabletWelcomeBanner CTA Buka Kasir POS memakai navy #1A2B48 radius 10',
      (tester) async {
        tester.view.physicalSize = const Size(1024, 720);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              ...mainNavigationOverrides(
                role: StoreRole.owner,
                fakeRegister: false,
              ),
              cashRegisterStatusProvider.overrideWithValue(
                const CashRegisterStatus(CashRegisterMode.closed),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const Scaffold(body: TabletWelcomeBanner()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final buttonFinder = find.widgetWithText(
          ElevatedButton,
          'Buka Kasir POS',
        );
        expect(buttonFinder, findsOneWidget);
        final button = tester.widget<ElevatedButton>(buttonFinder);
        final bg = button.style?.backgroundColor?.resolve({});
        expect(bg, AppColors.primary);
        final shape =
            button.style?.shape?.resolve({}) as RoundedRectangleBorder?;
        expect(shape?.borderRadius, BorderRadius.circular(AppTheme.radiusMd));
        expect(find.text('Kasir belum dibuka'), findsNothing);
      },
    );

    for (final size in [const Size(360, 800), const Size(1024, 720)]) {
      testWidgets(
        'Kasir belum dibuka tampil TEPAT SATU kali di DashboardScreen $size',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);

          await tester.pumpWidget(
            ProviderScope(
              retry: (_, _) => null,
              overrides: [
                ...mainNavigationOverrides(
                  role: StoreRole.owner,
                  fakeRegister: false,
                  fakeSales: false,
                ),
                cashRegisterStatusProvider.overrideWithValue(
                  const CashRegisterStatus(CashRegisterMode.closed),
                ),
                activeShiftProvider.overrideWith(_NullActiveShift.new),
                authorizedRegistersProvider.overrideWith((_) async => const []),
                openShiftsScopeProvider.overrideWithValue(null),
                dailySalesProvider.overrideWith((_) async => sampleSales()),
                recentTransactionsProvider.overrideWith((_) async => const []),
              ],
              child: MaterialApp(
                theme: AppTheme.lightTheme,
                home: const DashboardScreen(),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('Kasir belum dibuka'), findsOneWidget);
          if (size.width >= 600) {
            expect(find.byType(TabletMetricsRow), findsOneWidget);
            expect(find.byType(AppKpiStrip), findsOneWidget);
            expect(find.byType(TabletPaymentMethodsCard), findsOneWidget);
            expect(find.byType(TabletRecentTransactionsCard), findsOneWidget);
            expect(find.byType(TabletLowStockCard), findsOneWidget);
          }
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets(
      'Kasir belum dibuka & AppKpiStrip di CashierDashboardView',
      (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          ProviderScope(
            retry: (_, _) => null,
            overrides: [
              ...mainNavigationOverrides(
                role: StoreRole.cashier,
                fakeRegister: false,
                fakeSales: false,
              ),
              cashRegisterStatusProvider.overrideWithValue(
                const CashRegisterStatus(CashRegisterMode.closed),
              ),
              dailySalesProvider.overrideWith((_) async => sampleSales()),
              recentTransactionsProvider.overrideWith((_) async => const []),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const DashboardScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Kasir belum dibuka'), findsOneWidget);
        expect(find.byType(AppKpiStrip), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
