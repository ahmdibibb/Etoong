import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../config/luxury_theme.dart';
import '../../widgets/hamburger_button.dart';
import '../../widgets/app_drawer.dart';
import '../../providers/report_provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/report_pdf_service.dart';
import '../dashboard/widgets/transaction_detail_sheet.dart';
import '../dashboard/widgets/transaction_tile.dart';
import 'widgets/report_date_filter.dart';
import 'widgets/report_summary_cards.dart';
import 'widgets/report_payment_methods.dart';
import 'widgets/report_revenue_chart.dart';
import 'widgets/report_top_products.dart';
import 'widgets/report_expenses_section.dart';

class ReportScreen extends ConsumerStatefulWidget {
  const ReportScreen({super.key});

  @override
  ConsumerState<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends ConsumerState<ReportScreen> {
  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(reportFilterProvider);
    final reportAsync = ref.watch(reportDataProvider);

    return Scaffold(
      backgroundColor: AppColors.stitchBg,
      drawer: const AppDrawer(),
      body: SafeArea(
        child: RefreshIndicator(
          color: AppColors.stitchPrimary,
          backgroundColor: Colors.white,
          onRefresh: () async {
            ref.invalidate(reportDataProvider);
          },
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(top: 10, bottom: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ─── Header (Stitch Top Bar) ───
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: Row(
                    children: [
                      const AppHamburgerButton(),
                      const SizedBox(width: 10),
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: AppColors.stitchAccent,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(
                          Icons.bar_chart_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Laporan',
                          style: GoogleFonts.inter(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: AppColors.stitchTextDark,
                            letterSpacing: -0.3,
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: () => _exportPdf(context, ref),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.stitchPrimary,
                            borderRadius: BorderRadius.circular(20),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.stitchPrimary.withValues(
                                  alpha: 0.25,
                                ),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.file_download_outlined,
                                color: Colors.white,
                                size: 16,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'Unduh PDF',
                                style: GoogleFonts.inter(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // ─── Period Date Filter Tabs & Pill ───
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20),
                  child: ReportDateFilter(),
                ),

                const SizedBox(height: 16),

                // ─── Stats & Report Sections ───
                reportAsync.when(
                  data: (report) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // KPI Summary Cards
                      ReportSummaryCards(report: report),

                      const SizedBox(height: 16),

                      // Breakdown Metode Pembayaran (Stitch Card)
                      ReportPaymentMethods(report: report),

                      const SizedBox(height: 16),

                      // Tren Pendapatan (Line Chart)
                      ReportRevenueChart(report: report, period: filter.period),

                      const SizedBox(height: 16),

                      // Produk Terlaris (Stitch Top Ranking List)
                      ReportTopProducts(report: report),

                      const SizedBox(height: 16),

                      // Pengeluaran Operasional (Preserving Kalkulasi Feature)
                      ReportExpensesSection(report: report),

                      const SizedBox(height: 16),

                      // Riwayat Transaksi (Stitch Section)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 4,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 3.5,
                                  height: 15,
                                  decoration: BoxDecoration(
                                    color: AppColors.stitchPrimary,
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'Riwayat Transaksi',
                                  style: GoogleFonts.inter(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.stitchTextDark,
                                  ),
                                ),
                              ],
                            ),
                            if (report.transactions.length > 5)
                              GestureDetector(
                                onTap: () => context.push('/all-transactions'),
                                child: Text(
                                  'Lihat Semua',
                                  style: GoogleFonts.inter(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.stitchPrimary,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),

                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Container(
                          decoration: AppColors.cardDecoration(radius: 16),
                          child: report.transactions.isEmpty
                              ? Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 28,
                                  ),
                                  child: Center(
                                    child: Column(
                                      children: [
                                        const Icon(
                                          Icons.receipt_long_outlined,
                                          size: 36,
                                          color: AppColors.stitchTextMuted,
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          'Tidak ada transaksi pada periode ini',
                                          style: GoogleFonts.inter(
                                            fontSize: 12,
                                            color: AppColors.stitchTextMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                )
                              : ListView.separated(
                                  shrinkWrap: true,
                                  physics: const NeverScrollableScrollPhysics(),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 4,
                                  ),
                                  itemCount: report.transactions.length > 5
                                      ? 5
                                      : report.transactions.length,
                                  separatorBuilder: (_, _) => Divider(
                                    height: 1,
                                    indent: 14,
                                    endIndent: 14,
                                    color: AppColors.stitchBorder.withValues(
                                      alpha: 0.7,
                                    ),
                                  ),
                                  itemBuilder: (context, index) {
                                    return Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 8,
                                      ),
                                      child: TransactionTile(
                                        transaction: report.transactions[index],
                                        onTap: () =>
                                            TransactionDetailSheet.show(
                                              context,
                                              report.transactions[index],
                                            ),
                                      ),
                                    );
                                  },
                                ),
                        ),
                      ),

                      // ─── Export Laporan Lengkap (Stitch Bottom Button) ───
                      const SizedBox(height: 24),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Column(
                          children: [
                            SizedBox(
                              width: double.infinity,
                              height: 48,
                              child: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.stitchPrimary,
                                  foregroundColor: Colors.white,
                                  elevation: 2,
                                  shadowColor: AppColors.stitchPrimary
                                      .withValues(alpha: 0.35),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                onPressed: () => _exportPdf(context, ref),
                                icon: const Icon(
                                  Icons.download_rounded,
                                  size: 20,
                                ),
                                label: Text(
                                  'Export Laporan Lengkap (PDF)',
                                  style: GoogleFonts.inter(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Format laporan memenuhi standar akuntansi pembukuan Kopras.',
                              style: GoogleFonts.inter(
                                fontSize: 11,
                                color: AppColors.stitchTextMuted,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 32),
                    ],
                  ),
                  loading: () => const Padding(
                    padding: EdgeInsets.all(60),
                    child: Center(
                      child: CircularProgressIndicator(
                        color: AppColors.stitchPrimary,
                      ),
                    ),
                  ),
                  error: (e, _) => Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'Error: $e',
                        style: GoogleFonts.inter(
                          color: AppColors.stitchTextMuted,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _exportPdf(BuildContext context, WidgetRef ref) async {
    final reportAsync = ref.read(reportDataProvider);
    final settings = ref.read(settingsProvider);
    final filter = ref.read(reportFilterProvider);

    reportAsync.whenData((report) async {
      await ReportPdfService.exportPdf(
        report: report,
        settings: settings,
        filter: filter,
      );
    });
  }
}
