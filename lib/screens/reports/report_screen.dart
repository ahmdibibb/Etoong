import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../config/app_theme.dart';
import '../../config/permissions.dart';
import '../../models/financial_report.dart';
import '../../models/transaction.dart';
import '../../providers/report_provider.dart';
import '../../providers/rbac_provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/report_excel_service.dart';
import '../../services/report_pdf_service.dart';
import '../../utils/app_logger.dart';
import '../../utils/responsive.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/hamburger_button.dart';
import '../dashboard/widgets/transaction_detail_sheet.dart';
import '../dashboard/widgets/transaction_tile.dart';
import 'widgets/report_date_filter.dart';
import 'widgets/report_dimension_filter.dart';
import 'widgets/report_expenses_section.dart';
import 'widgets/report_payment_methods.dart';
import 'widgets/report_reconciliation_banner.dart';
import 'widgets/report_revenue_chart.dart';
import 'widgets/report_summary_cards.dart';
import 'widgets/report_top_products.dart';

/// Layar Laporan.
///
/// Semua angka berasal dari satu DTO server ([FinancialReport]) yang juga
/// dipakai PDF dan Excel. Layar ini tidak menjumlahkan transaksi sendiri, dan
/// setiap keadaan (memuat, gagal, kosong, sebagian) punya tampilan eksplisit
/// dengan tombol coba lagi.
class ReportScreen extends ConsumerStatefulWidget {
  const ReportScreen({super.key});

  @override
  ConsumerState<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends ConsumerState<ReportScreen> {
  bool _exportingPdf = false;
  bool _exportingExcel = false;

  @override
  Widget build(BuildContext context) {
    // Fail-closed: saat izin masih dimuat atau gagal dibaca, `canWidget`
    // mengembalikan false sehingga layar menolak lebih dulu.
    final canView = canWidget(ref, Perm.reportsView);
    if (!canView) {
      // Rute sudah dijaga `defaultRouteAccessPolicy`; layar tetap menolak
      // sendiri agar data laporan tidak pernah diminta saat izin belum
      // diketahui/gagal.
      return _buildNoAccessScaffold();
    }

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
            ref.invalidate(reportTransactionsProvider);
            await ref.read(reportDataProvider.future);
          },
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(top: 10, bottom: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeader(),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: const [
                      ReportDateFilter(),
                      ReportDimensionFilter(),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                reportAsync.when(
                  data: (report) => _buildBody(report),
                  loading: () => const _ReportLoading(),
                  error: (error, _) => _ReportError(
                    error: error,
                    onRetry: () {
                      ref.invalidate(reportDataProvider);
                      ref.invalidate(reportTransactionsProvider);
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ─── Header ───
  //
  // Aksi ekspor di header sengaja ikon-saja dengan tooltip: pada layar sempit
  // dan text scale besar, label teks di samping judul tidak muat. Tombol
  // berlabel lengkap tetap tersedia di footer ("Unduh PDF"/"Unduh Excel"),
  // jadi tidak ada aksi yang hilang.
  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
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
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF0F172A),
                letterSpacing: -0.3,
              ),
            ),
          ),
          _HeaderAction(
            icon: Icons.table_view_outlined,
            tooltip: 'Ekspor Excel',
            busy: _exportingExcel,
            onTap: _exportingExcel ? null : _exportExcel,
          ),
          const SizedBox(width: 6),
          _HeaderAction(
            icon: Icons.picture_as_pdf_outlined,
            tooltip: 'Ekspor PDF',
            busy: _exportingPdf,
            onTap: _exportingPdf ? null : _exportPdf,
          ),
        ],
      ),
    );
  }

  Widget _buildNoAccessScaffold() {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      drawer: context.isTablet ? null : const AppDrawer(),
      body: SafeArea(
        child: SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: MediaQuery.sizeOf(context).height * 0.5,
            ),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.lock_outline_rounded,
                      size: 44,
                      color: Color(0xFF64748B),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Anda tidak memiliki izin melihat laporan.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Laporan penjualan, pengeluaran, dan rekonsiliasi '
                      'memerlukan izin reports.view. Minta pemilik toko '
                      'memberikannya bila Anda perlu memantau angka ini.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        color: const Color(0xFF64748B),
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(FinancialReport report) {
    if (report.isEmpty && report.expenses.isEmpty) {
      return _ReportEmpty(
        onRetry: () {
          ref.invalidate(reportDataProvider);
          ref.invalidate(reportTransactionsProvider);
        },
      );
    }

    final content = context.isTablet
        ? _buildTabletBody(report)
        : _buildPhoneBody(report);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ReportReconciliationBanner(reconciliation: report.reconciliation),
        content,
      ],
    );
  }

  Widget _buildPhoneBody(FinancialReport report) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ReportSummaryCards(report: report),
        const SizedBox(height: 16),
        ReportPaymentMethods(report: report),
        const SizedBox(height: 16),
        ReportRevenueChart(report: report),
        const SizedBox(height: 16),
        ReportTopProducts(report: report),
        const SizedBox(height: 16),
        ReportExpensesSection(report: report),
        const SizedBox(height: 16),
        _buildTransactionHistory(report),
        _buildExportFooter(report),
      ],
    );
  }

  // ─── Tablet: dua kolom supaya laporan terbaca tanpa menggulir panjang ───
  Widget _buildTabletBody(FinancialReport report) {
    final chartHeight = context.screenHeight > 800 ? 310.0 : 250.0;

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
        _buildExportFooter(report),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _buildTransactionHistory(FinancialReport report) {
    final transactionsAsync = ref.watch(reportTransactionsProvider);
    final isOrganization = report.meta.scope == ReportScope.organization;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
          // Wrap, bukan Row: pada text scale besar tombol pindah ke baris
          // berikutnya alih-alih memotong judul.
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Text(
                'Riwayat Transaksi',
                style: GoogleFonts.inter(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF0F172A),
                ),
              ),
              TextButton(
                onPressed: () => context.push('/all-transactions'),
                style: TextButton.styleFrom(
                  minimumSize: const Size(44, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  foregroundColor: const Color(0xFF0F172A),
                ),
                child: Text(
                  'Lihat Semua',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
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
            child: isOrganization
                ? const _HistoryNotice(
                    message:
                        'Daftar nota tidak ditampilkan pada cakupan semua '
                        'cabang. Angka pada kartu di atas tetap agregat semua '
                        'cabang yang boleh Anda lihat.',
                  )
                : transactionsAsync.when(
                    data: (transactions) => _buildHistoryList(transactions),
                    loading: () => const Padding(
                      padding: EdgeInsets.symmetric(vertical: 28),
                      child: Center(
                        child: SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                      ),
                    ),
                    error: (error, _) => Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 20,
                        horizontal: 16,
                      ),
                      child: Column(
                        children: [
                          Text(
                            'Daftar transaksi gagal dimuat.',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.inter(
                              fontSize: 12.5,
                              color: const Color(0xFF64748B),
                            ),
                          ),
                          const SizedBox(height: 8),
                          TextButton.icon(
                            onPressed: () =>
                                ref.invalidate(reportTransactionsProvider),
                            icon: const Icon(Icons.refresh_rounded, size: 16),
                            label: const Text('Coba lagi'),
                            style: TextButton.styleFrom(
                              foregroundColor: const Color(0xFF0F172A),
                              minimumSize: const Size(44, 40),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildHistoryList(List<Transaction> transactions) {
    if (transactions.isEmpty) {
      return Padding(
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
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontSize: 12.5,
                  color: const Color(0xFF64748B),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final visible = transactions.length > 5
        ? transactions.take(5).toList(growable: false)
        : transactions;

    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(vertical: 4),
      itemCount: visible.length,
      separatorBuilder: (_, _) => const Divider(
        height: 1,
        indent: 14,
        endIndent: 14,
        color: Color(0xFFF1F5F9),
      ),
      itemBuilder: (context, index) {
        final transaction = visible[index];
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: TransactionTile(
            transaction: transaction,
            onTap: () => TransactionDetailSheet.show(context, transaction),
          ),
        );
      },
    );
  }

  Widget _buildExportFooter(FinancialReport report) {
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: SizedBox(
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
                      onPressed: _exportingPdf ? null : _exportPdf,
                      icon: _exportingPdf
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.picture_as_pdf_outlined, size: 18),
                      label: Text(
                        'Unduh PDF',
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF0F172A),
                        backgroundColor: Colors.white,
                        side: const BorderSide(color: Color(0xFFE2E8F0)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: _exportingExcel ? null : _exportExcel,
                      icon: _exportingExcel
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Color(0xFF0F172A),
                              ),
                            )
                          : const Icon(Icons.table_view_outlined, size: 18),
                      label: Text(
                        'Unduh Excel',
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'PDF dan Excel memakai angka yang sama dengan layar ini. '
              'Angka dihitung di server dari ledger.',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 11,
                color: const Color(0xFF64748B),
                height: 1.35,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _exportPdf() async {
    final report = ref.read(reportDataProvider).asData?.value;
    if (report == null) {
      _notify('Laporan belum selesai dimuat. Coba lagi setelah data muncul.');
      return;
    }

    setState(() => _exportingPdf = true);
    try {
      final transactions =
          ref.read(reportTransactionsProvider).asData?.value ?? const [];
      await ReportPdfService.exportPdf(
        report: report,
        settings: ref.read(settingsProvider),
        filter: ref.read(reportFilterProvider),
        transactions: transactions,
      );
    } catch (error, stackTrace) {
      AppLogger.error(
        'Gagal mengekspor PDF laporan',
        tag: 'ReportScreen',
        error: error,
        stackTrace: stackTrace,
      );
      _notify('PDF gagal dibuat. Coba lagi.');
    } finally {
      if (mounted) setState(() => _exportingPdf = false);
    }
  }

  Future<void> _exportExcel() async {
    final report = ref.read(reportDataProvider).asData?.value;
    if (report == null) {
      _notify('Laporan belum selesai dimuat. Coba lagi setelah data muncul.');
      return;
    }

    setState(() => _exportingExcel = true);
    try {
      final transactions =
          ref.read(reportTransactionsProvider).asData?.value ?? const [];
      await const ReportExcelService().exportAndShare(
        report: report,
        filter: ref.read(reportFilterProvider),
        settings: ref.read(settingsProvider),
        transactions: transactions,
      );
    } catch (error, stackTrace) {
      AppLogger.error(
        'Gagal mengekspor Excel laporan',
        tag: 'ReportScreen',
        error: error,
        stackTrace: stackTrace,
      );
      _notify('Excel gagal dibuat. Coba lagi.');
    } finally {
      if (mounted) setState(() => _exportingExcel = false);
    }
  }

  void _notify(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: GoogleFonts.inter(fontSize: 13)),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}

class _HeaderAction extends StatelessWidget {
  const _HeaderAction({
    required this.icon,
    required this.tooltip,
    required this.busy,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final bool busy;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 44,
      height: 44,
      child: IconButton(
        onPressed: onTap,
        tooltip: tooltip,
        style: IconButton.styleFrom(
          foregroundColor: Colors.white,
          backgroundColor: onTap == null
              ? const Color(0xFF475569)
              : const Color(0xFF0F172A),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        icon: busy
            ? const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : Icon(icon, size: 18),
      ),
    );
  }
}

class _HistoryNotice extends StatelessWidget {
  const _HistoryNotice({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.info_outline_rounded,
            size: 20,
            color: Color(0xFF64748B),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: GoogleFonts.inter(
                fontSize: 11.5,
                color: const Color(0xFF475569),
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReportLoading extends StatelessWidget {
  const _ReportLoading();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 64),
      child: Center(
        child: Column(
          children: [
            SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(
                strokeWidth: 2.4,
                color: Color(0xFF0F172A),
              ),
            ),
            SizedBox(height: 12),
            Text(
              'Menghitung laporan dari ledger…',
              style: TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReportError extends StatelessWidget {
  const _ReportError({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
          children: [
            const Icon(
              Icons.error_outline_rounded,
              size: 32,
              color: Color(0xFFB91C1C),
            ),
            const SizedBox(height: 10),
            Text(
              'Laporan gagal dimuat',
              style: GoogleFonts.inter(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Server menolak atau tidak merespons permintaan laporan. '
              'Periksa koneksi dan izin akses laporan Anda.',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 12,
                color: const Color(0xFF64748B),
                height: 1.35,
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 44,
              child: ElevatedButton.icon(
                onPressed: onRetry,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0F172A),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: Text(
                  'Coba lagi',
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReportEmpty extends StatelessWidget {
  const _ReportEmpty({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: AppColors.cardDecoration(radius: 14),
        child: Column(
          children: [
            const Icon(
              Icons.insights_outlined,
              size: 34,
              color: AppColors.inkMuted,
            ),
            const SizedBox(height: 10),
            Text(
              'Belum ada transaksi pada periode ini',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Coba ubah periode, cabang, atau filter metode bayar. '
              'Angka nol berarti tidak ada penjualan tercatat, bukan data '
              'yang gagal dimuat.',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 12,
                color: AppColors.inkMuted,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 44,
              child: OutlinedButton.icon(
                onPressed: onRetry,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.ink,
                  side: const BorderSide(color: AppColors.border),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: Text(
                  'Muat ulang',
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
