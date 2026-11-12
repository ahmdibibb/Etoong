import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:etoong/providers/transaction_provider.dart';
import 'package:etoong/screens/dashboard/widgets/tablet_weekly_sales_chart_card.dart';

/// Kartu grafik mingguan adalah satu-satunya widget dashboard tablet yang
/// belum pernah ada di repo (file-nya hilang sementara `dashboard_screen.dart`
/// sudah mengimpornya, sehingga build gagal). Tes ini menjaga dua hal:
/// widget benar-benar bisa dirender, dan angkanya mengikuti `dailySalesProvider`.
void main() {
  setUpAll(() {
    // Tes tidak boleh mengunduh berkas font dari jaringan.
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  Future<void> pump(WidgetTester tester, List<Map<String, dynamic>> sales) {
    return tester.pumpWidget(
      ProviderScope(
        overrides: [dailySalesProvider.overrideWith((ref) async => sales)],
        child: const MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 720,
              child: TabletWeeklySalesChartCard(),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('menampilkan total, rata-rata, dan hari terbaik', (tester) async {
    await pump(tester, [
      {'date': '2026-10-24', 'total': 100000},
      {'date': '2026-10-25', 'total': 300000},
      {'date': '2026-10-26', 'total': 400000},
      {'date': '2026-10-27', 'total': 0},
      {'date': '2026-10-28', 'total': 0},
      {'date': '2026-10-29', 'total': 0},
      {'date': '2026-10-30', 'total': 0},
    ]);
    await tester.pumpAndSettle();

    // 100.000 + 300.000 + 400.000
    expect(find.text('Rp 800.000'), findsOneWidget);
    // 800.000 / 7 hari
    expect(find.text('Rp 114.285'), findsOneWidget);
    expect(find.text('Tren Penjualan Bersih Mingguan'), findsOneWidget);
    expect(find.textContaining('Hari terbaik'), findsOneWidget);
    expect(find.textContaining('Rp 400.000'), findsOneWidget);
    expect(find.text('Belum ada transaksi dalam 7 hari terakhir'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('menampilkan keadaan kosong saat 7 hari tanpa transaksi', (
    tester,
  ) async {
    await pump(tester, [
      {'date': '2026-10-24', 'total': 0},
      {'date': '2026-10-25', 'total': 0},
      {'date': '2026-10-26', 'total': 0},
      {'date': '2026-10-27', 'total': 0},
      {'date': '2026-10-28', 'total': 0},
      {'date': '2026-10-29', 'total': 0},
      {'date': '2026-10-30', 'total': 0},
    ]);
    await tester.pumpAndSettle();

    expect(
      find.text('Belum ada transaksi dalam 7 hari terakhir'),
      findsOneWidget,
    );
    expect(find.text('Rp 0'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}