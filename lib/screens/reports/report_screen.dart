import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../config/app_theme.dart';
import '../../widgets/hamburger_button.dart';
import '../../widgets/app_drawer.dart';
import '../../providers/report_provider.dart';
import '../../providers/settings_provider.dart';
import '../../utils/responsive.dart';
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
      backgroundColor: const Color(0xFFF8FAFC),
      // Di tablet navigasi sudah ada di rail, drawer tidak dipakai.
      drawer: context.isTablet ? null : const AppDrawer(),
      body: SafeArea(
        child: RefreshIndicator(
          color: const Color(0xFF0F172A),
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
                // ─── Header Top Bar ───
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
                          color: const Color(0xFF0F172A),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(
                          Icons.analytics_outlined,
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Laporan',
                          style: GoogleFonts.inter(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF0F172A),
                            letterSpacing: -0.3,
                          ),
                        ),
                      ),
                      InkWell(
                        onTap: () => _exportPdf(context, ref),
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0F172A),
                            borderRadius: BorderRadius.circular(8),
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
                                  fontSize: 11.5,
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

                // ─── Period Date Filter Tabs & Navigation ───
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20),
                  child: ReportDateFilter(),
                ),

                const SizedBox(height: 16),

                // ─── Stats & Report Sections ───
                reportAsync.when(
                  data: (report) => context.isTablet
                      ? _buildTabletBody(report)
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // KPI Summary Cards
                            ReportSummaryCards(report: report),

                            const SizedBox(height: 16),

                            // Breakdown Metode Pembayaran (Kartu Metode Pembayaran)
                            ReportPaymentMethods(report: report),

                            const SizedBox(height: 16),

                            // Tren Pendapatan (Line Chart)
                            ReportRevenueChart(
                              report: report,
                              period: filter.period,
                            ),

                            const SizedBox(height: 16),

                            // Produk Terlaris (Daftar Peringkat)
                            ReportTopProducts(report: report),

                            const SizedBox(height: 16),

                            // Pengeluaran Operasional (Rekap Kas)
                            ReportExpensesSection(report: report),

                            const SizedBox(height: 16),

                            _buildTransactionHistory(report),

                            _buildExportFooter(),
                          ],
                        ),
                  loading: () => const Padding(
                    padding: EdgeInsets.all(60),
                    child: Center(
                      child: CircularProgressIndicator(
                        color: Color(0xFF0F172A),
                      ),
                    ),
                  ),
                  error: (e, _) => Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'Error: $e',
                        style: GoogleFonts.inter(
                          color: AppColors.inkMuted,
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

  // ─── Tablet: dua kolom supaya laporan terbaca tanpa menggulir panjang ───
  Widget _buildTabletBody(ReportData report) {
    final filter = ref.watch(reportFilterProvider);
    final chartHeight = context.screenHeight > 800 ? 310.0 : 250.0;

    // Tinggi baris atas mengikuti isi kolom kanan, bukan angka tetap: chart,
    // metode pembayaran, dan produk terlaris berpindah baris di bawah satu
    // sama lain tanpa batas tinggi yang bisa memicu overflow.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 5,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: ReportSummaryCards(report: report),
              ),
            ),
            Expanded(
              flex: 6,
              child: Padding(
                padding: const EdgeInsets.only(right: 20, bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ReportRevenueChart(
                      report: report,
                      period: filter.period,
                      chartHeight: chartHeight,
                    ),
                    const SizedBox(height: 16),
                    ReportPaymentMethods(report: report),
                    const SizedBox(height: 16),
                    ReportTopProducts(report: report),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: ReportExpensesSection(report: report)),
            Expanded(child: _buildTransactionHistory(report)),
          ],
        ),
        _buildExportFooter(),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _buildTransactionHistory(ReportData report) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Riwayat Transaksi',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0F172A),
                  ),
                ),
              ),
              if (report.transactions.length > 5) ...[
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: () => context.push('/all-transactions'),
                  child: Text(
                    'Lihat Semua',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF0F172A),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE2E8F0)),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x040F172A),
                  blurRadius: 8,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: report.transactions.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 28),
                    child: Center(
                      child: Column(
                        children: [
                          const Icon(
                            Icons.receipt_long_outlined,
                            size: 36,
                            color: Color(0xFF94A3B8),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Tidak ada transaksi pada periode ini',
                            style: GoogleFonts.inter(
                              fontSize: 12.5,
                              color: const Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    itemCount: report.transactions.length > 5
                        ? 5
                        : report.transactions.length,
                    separatorBuilder: (_, _) => const Divider(
                      height: 1,
                      indent: 14,
                      endIndent: 14,
                      color: Color(0xFFF1F5F9),
                    ),
                    itemBuilder: (context, index) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        child: TransactionTile(
                          transaction: report.transactions[index],
                          onTap: () => TransactionDetailSheet.show(
                            context,
                            report.transactions[index],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildExportFooter() {
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Column(
          children: [
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0F172A),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () => _exportPdf(context, ref),
                icon: const Icon(Icons.download_rounded, size: 18),
                label: Text(
                  'Export Laporan Lengkap (PDF)',
                  style: GoogleFonts.inter(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Format laporan memenuhi standar pembukuan ritel Etoong.',
              style: GoogleFonts.inter(
                fontSize: 11,
                color: const Color(0xFF64748B),
              ),
              textAlign: TextAlign.center,
            ),
          ],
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
