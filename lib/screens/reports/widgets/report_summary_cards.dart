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
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
      color: AppColors.surface,
      child: Column(
        children: [
          _luxuryStatRow(
            label: 'Total Pendapatan',
            value: formatCurrency(report.totalSales),
            icon: Icons.account_balance_wallet_outlined,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Divider(color: AppColors.border.withValues(alpha: 0.5), height: 1),
          ),
          _luxuryStatRow(
            label: 'Total Transaksi',
            value: '${report.totalTransactions}',
            icon: Icons.receipt_long_outlined,
            isSmall: true,
          ),
          const SizedBox(height: 12),
          _luxuryStatRow(
            label: 'Produk Terjual',
            value: '${report.totalProductsSold}',
            icon: Icons.inventory_2_outlined,
            isSmall: true,
          ),
        ],
      ),
    );
  }

  Widget _luxuryStatRow({
    required String label,
    required String value,
    required IconData icon,
    bool isSmall = false,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: GoogleFonts.inter(
                fontSize: isSmall ? 24 : 32,
                fontWeight: FontWeight.w700,
                color: AppColors.goldLight,
                letterSpacing: -0.5,
              ),
            ),
          ],
        ),
        Icon(icon, color: AppColors.goldBase.withValues(alpha: 0.5), size: isSmall ? 28 : 36),
      ],
    );
  }
}
