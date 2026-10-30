import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../config/app_theme.dart';
import '../../../features/rekap_kas/providers/rekap_kas_providers.dart';
import '../../../providers/transaction_provider.dart';
import '../../../utils/currency_formatter.dart';

/// Key Metrics Row (4 Cards - Stitch POS Style)
/// Menampilkan: Penjualan Hari Ini, Total Pengeluaran, Kas di Laci, dan Rata-rata Transaksi.
class StitchMetricsRow extends ConsumerWidget {
  const StitchMetricsRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final todayTotal = ref.watch(todayTotalSalesProvider);
    final todayStatsAsync = ref.watch(todayStatsProvider);
    final todaySummaryAsync = ref.watch(todaySummaryProvider);

    final txCount = todayStatsAsync.when(
      data: (stats) => (stats['count'] as num?)?.toInt() ?? 0,
      loading: () => 0,
      error: (_, _) => 0,
    );

    final dailySummary = todaySummaryAsync.when(
      data: (val) => val,
      loading: () => null,
      error: (e, s) => null,
    );
    final totalExpenses = dailySummary?.totalExpenses ?? 0;
    final grossIncome = dailySummary?.grossIncome ?? todayTotal;
    final netCash = dailySummary != null ? dailySummary.netProfit : (grossIncome - totalExpenses);
    final avgBasket = txCount > 0 ? (todayTotal ~/ txCount) : 0;

    return Row(
      children: [
        // ─── Stat 1: Penjualan Hari Ini ───
        Expanded(
          child: _MetricCard(
            title: 'Penjualan Hari Ini',
            amount: formatCurrency(todayTotal),
            icon: Icons.trending_up_rounded,
            iconBg: AppColors.stitchChipBg,
            iconColor: AppColors.stitchPrimary,
            bottomWidget: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '$txCount Pesanan selesai',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: AppColors.stitchTextMuted,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.stitchChipBg,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    '+14.2%',
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppColors.stitchPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),

        const SizedBox(width: 14),

        // ─── Stat 2: Total Pengeluaran ───
        Expanded(
          child: _MetricCard(
            title: 'Total Pengeluaran',
            amount: formatCurrency(totalExpenses),
            icon: Icons.receipt_long_rounded,
            iconBg: AppColors.stitchUnpaidBg,
            iconColor: AppColors.stitchUnpaid,
            bottomWidget: Text(
              'Belanja Bahan & Operasional',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                fontSize: 12,
                color: AppColors.stitchTextMuted,
              ),
            ),
          ),
        ),

        const SizedBox(width: 14),

        // ─── Stat 3: Kas di Laci ───
        Expanded(
          child: _MetricCard(
            title: 'Kas di Laci (Cash Drawer)',
            amount: formatCurrency(netCash),
            amountColor: AppColors.stitchPrimary,
            icon: Icons.savings_outlined,
            iconBg: AppColors.stitchContainerLow,
            iconColor: const Color(0xFF006877),
            bottomWidget: Text(
              'Saldo Awal + Tunai Masuk',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                fontSize: 12,
                color: AppColors.stitchTextMuted,
              ),
            ),
          ),
        ),

        const SizedBox(width: 14),

        // ─── Stat 4: Rata-rata Transaksi ───
        Expanded(
          child: _MetricCard(
            title: 'Rata-rata Transaksi',
            amount: formatCurrency(avgBasket),
            icon: Icons.calculate_outlined,
            iconBg: const Color(0xFFDAEAF8),
            iconColor: AppColors.stitchAccent,
            bottomWidget: Text(
              'Rasio basket belanja stabil',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                fontSize: 12,
                color: AppColors.stitchTextMuted,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.title,
    required this.amount,
    this.amountColor,
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.bottomWidget,
  });

  final String title;
  final String amount;
  final Color? amountColor;
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final Widget bottomWidget;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.stitchBorder),
        boxShadow: const [
          BoxShadow(
            color: Color(0x06000000),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Top Title & Icon
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: AppColors.stitchTextMuted,
                  ),
                ),
              ),
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                alignment: Alignment.center,
                child: Icon(icon, size: 18, color: iconColor),
              ),
            ],
          ),

          const SizedBox(height: 10),

          // Large Price
          Text(
            amount,
            style: GoogleFonts.inter(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: amountColor ?? AppColors.stitchTextDark,
              letterSpacing: -0.5,
            ),
          ),

          const SizedBox(height: 8),

          // Bottom Supporting Details
          bottomWidget,
        ],
      ),
    );
  }
}

