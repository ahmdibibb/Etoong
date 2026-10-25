import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../config/luxury_theme.dart';
import '../../../providers/report_provider.dart';
import '../../../utils/currency_formatter.dart';

class ReportSummaryCards extends StatelessWidget {
  final ReportData report;

  const ReportSummaryCards({super.key, required this.report});

  @override
  Widget build(BuildContext context) {
    final ticketSize = report.totalTransactions > 0
        ? (report.totalSales / report.totalTransactions).round()
        : 0;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        children: [
          // ─── Card 1: Total Penjualan ───
          Container(
            padding: const EdgeInsets.all(16),
            decoration: AppColors.cardDecoration(radius: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Total Penjualan',
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: AppColors.stitchTextMuted,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          formatCurrency(report.totalSales),
                          style: GoogleFonts.inter(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            color: AppColors.stitchTextDark,
                            letterSpacing: -0.5,
                          ),
                        ),
                      ],
                    ),
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: AppColors.stitchChipBg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.payments_outlined,
                        size: 20,
                        color: AppColors.stitchPrimary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.stitchSurface2,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(
                            report.operatingResult >= 0
                                ? Icons.trending_up_rounded
                                : Icons.warning_amber_rounded,
                            size: 16,
                            color: report.operatingResult >= 0
                                ? AppColors.stitchPrimary
                                : const Color(0xFFE04F5F),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Sisa Kas Operasional',
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              color: AppColors.stitchTextMuted,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        formatCurrency(report.operatingResult),
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: report.operatingResult >= 0
                              ? AppColors.stitchPrimary
                              : const Color(0xFFE04F5F),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // ─── Card 2: Total Transaksi & Nilai Rata-rata ───
          Container(
            padding: const EdgeInsets.all(16),
            decoration: AppColors.cardDecoration(radius: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Total Transaksi',
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: AppColors.stitchTextMuted,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(
                              '${report.totalTransactions}',
                              style: GoogleFonts.inter(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                color: AppColors.stitchTextDark,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Transaksi Berhasil',
                              style: GoogleFonts.inter(
                                fontSize: 12,
                                color: AppColors.stitchTextMuted,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: AppColors.stitchContainerLow,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.receipt_long_outlined,
                        size: 20,
                        color: AppColors.stitchPrimary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.stitchSurface2,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.calculate_outlined,
                        size: 18,
                        color: AppColors.stitchAccent,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Nilai Rata-rata (Ticket Size)',
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            color: AppColors.stitchTextMuted,
                          ),
                        ),
                      ),
                      Text(
                        formatCurrency(ticketSize),
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.stitchTextDark,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // ─── Card 3: Dual Stat (Pengeluaran & Produk Terjual) ───
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: AppColors.cardDecoration(radius: 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Pengeluaran',
                            style: GoogleFonts.inter(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: AppColors.stitchTextMuted,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEECEE),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Icon(
                              Icons.trending_down_rounded,
                              size: 14,
                              color: Color(0xFFF04F5F),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        formatCurrency(report.totalExpenses),
                        style: GoogleFonts.inter(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppColors.stitchTextDark,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${report.expenses.length} item tercatat',
                        style: GoogleFonts.inter(
                          fontSize: 10,
                          color: AppColors.stitchTextMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: AppColors.cardDecoration(radius: 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Produk Terjual',
                            style: GoogleFonts.inter(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: AppColors.stitchTextMuted,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: AppColors.stitchContainerLow,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Icon(
                              Icons.inventory_2_outlined,
                              size: 14,
                              color: AppColors.stitchPrimary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${report.totalProductsSold}',
                        style: GoogleFonts.inter(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppColors.stitchTextDark,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Total item terjual',
                        style: GoogleFonts.inter(
                          fontSize: 10,
                          color: AppColors.stitchTextMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
