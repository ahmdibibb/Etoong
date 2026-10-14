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
import '../dashboard/widgets/chart_widgets.dart' show PaymentMethodPieChart;
import '../dashboard/widgets/transaction_detail_sheet.dart';
import '../dashboard/widgets/transaction_tile.dart';
import 'widgets/report_date_filter.dart';
import 'widgets/report_summary_cards.dart';
import 'widgets/report_revenue_chart.dart';
import 'widgets/report_top_products.dart';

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
      backgroundColor: AppColors.bg,
      drawer: const AppDrawer(),
      body: SafeArea(
        child: RefreshIndicator(
          color: AppColors.goldBase,
          backgroundColor: AppColors.surface,
          onRefresh: () async {
            ref.invalidate(reportDataProvider);
          },
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ─── Header ───
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
                  child: Row(
                    children: [
                      const AppHamburgerButton(),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          'Laporan Analitik',
                          style: GoogleFonts.playfairDisplay(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            color: AppColors.goldBase,
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: () => _exportPdf(context, ref),
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: const Icon(Icons.picture_as_pdf,
                              color: AppColors.goldBase, size: 20),
                        ),
                      ),
                    ],
                  ),
                ),
                
                const SizedBox(height: 24),

                // ─── Period Date Filter Tabs ───
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 24),
                  child: ReportDateFilter(),
                ),

                const SizedBox(height: 20),

                // ─── Stats & Content ───
                reportAsync.when(
                  data: (report) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Stat Cards - full width tanpa padding
                      ReportSummaryCards(report: report),

                      const SizedBox(height: 0),

                      // Chart - full width
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
                        color: AppColors.surface,
                        child: ReportRevenueChart(report: report, period: filter.period),
                      ),

                      const SizedBox(height: 8),

                      // Pie Chart - full width
                      Container(
                        width: double.infinity,
                        color: AppColors.surface,
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                        child: PaymentMethodPieChart(
                          cashPercentage: report.cashPercentage,
                          edcPercentage: report.edcPercentage,
                          transferPercentage: report.transferPercentage,
                          cashTotal: report.cashTotal,
                          edcTotal: report.edcTotal,
                          transferTotal: report.transferTotal,
                        ),
                      ),

                      const SizedBox(height: 8),

                      // Product Sales - full width
                      Container(
                        width: double.infinity,
                        color: AppColors.surface,
                        padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
                        child: ReportTopProducts(report: report),
                      ),

                      const SizedBox(height: 8),

                      // Transactions header
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Riwayat Transaksi',
                              style: GoogleFonts.playfairDisplay(
                                fontSize: 18,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            if (report.transactions.length > 5)
                              GestureDetector(
                                onTap: () => context.push('/all-transactions'),
                                child: const Text(
                                  'Lihat Semua',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    color: AppColors.goldBase,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Transactions list - full width
                      report.transactions.isEmpty
                          ? Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(32),
                              color: AppColors.surface,
                              child: const Center(
                                child: Column(
                                  children: [
                                    Icon(Icons.receipt_long_outlined,
                                        size: 48, color: AppColors.textSecondary),
                                    SizedBox(height: 8),
                                    Text(
                                      'Tidak ada transaksi pada periode ini',
                                      style: TextStyle(color: AppColors.textSecondary),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : Container(
                              width: double.infinity,
                              color: AppColors.surface,
                              child: ListView.separated(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
                                itemCount: report.transactions.length > 5 ? 5 : report.transactions.length,
                                separatorBuilder: (_, _) => Divider(height: 1, color: AppColors.border.withValues(alpha: 0.5)),
                                itemBuilder: (context, index) {
                                  return Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 8),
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
                      const SizedBox(height: 48),
                    ],
                  ),
                  loading: () => const Padding(
                    padding: EdgeInsets.all(40),
                    child: Center(child: CircularProgressIndicator(color: AppColors.goldBase)),
                  ),
                  error: (e, _) => Center(child: Text('Error: $e', style: const TextStyle(color: AppColors.textSecondary))),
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
