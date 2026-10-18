import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../config/luxury_theme.dart';
import '../../../providers/report_provider.dart';
import '../../../utils/currency_formatter.dart';

class ReportPaymentMethods extends StatelessWidget {
  final ReportData report;

  const ReportPaymentMethods({super.key, required this.report});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Section Header
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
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
                    'Metode Pembayaran',
                    style: GoogleFonts.inter(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.stitchTextDark,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.stitchChipBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '100% Tercatat',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.stitchPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),

        // Breakdown Card
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: AppColors.cardDecoration(radius: 16),
            child: Column(
              children: [
                _buildMethodItem(
                  icon: Icons.payments_outlined,
                  iconBg: AppColors.stitchChipBg,
                  iconColor: AppColors.stitchPrimary,
                  title: 'Tunai',
                  count: report.cashCount,
                  total: report.cashTotal,
                  percentage: report.cashPercentage,
                  barColor: AppColors.stitchAccent,
                ),
                const SizedBox(height: 14),
                _buildMethodItem(
                  icon: Icons.credit_card_outlined,
                  iconBg: AppColors.stitchContainerLow,
                  iconColor: AppColors.stitchPrimary,
                  title: 'Mesin EDC',
                  count: report.edcCount,
                  total: report.edcTotal,
                  percentage: report.edcPercentage,
                  barColor: AppColors.stitchPrimary,
                ),
                const SizedBox(height: 14),
                _buildMethodItem(
                  icon: Icons.qr_code_scanner_rounded,
                  iconBg: AppColors.stitchVariant.withValues(alpha: 0.4),
                  iconColor: const Color(0xFF006877),
                  title: 'Transfer / QRIS',
                  count: report.transferCount,
                  total: report.transferTotal,
                  percentage: report.transferPercentage,
                  barColor: const Color(0xFF81D3E4),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMethodItem({
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required String title,
    required int count,
    required int total,
    required double percentage,
    required Color barColor,
  }) {
    final progress = (percentage / 100.0).clamp(0.0, 1.0);

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: iconBg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, size: 18, color: iconColor),
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.stitchTextDark,
                      ),
                    ),
                    Text(
                      '$count Transaksi',
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        color: AppColors.stitchTextMuted,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  formatCurrency(total),
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.stitchTextDark,
                  ),
                ),
                Text(
                  '${percentage.toStringAsFixed(0)}%',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: barColor,
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: Container(
            height: 6,
            width: double.infinity,
            color: AppColors.stitchVariant.withValues(alpha: 0.5),
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: progress,
              child: Container(
                decoration: BoxDecoration(
                  color: barColor,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
