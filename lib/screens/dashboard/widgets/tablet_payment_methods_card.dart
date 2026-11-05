import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../config/app_theme.dart';
import '../../../providers/transaction_provider.dart';
import '../../../utils/currency_formatter.dart';

/// Payment Methods Distribution Breakdown (Tablet Dashboard Style)
/// Menampilkan perbandingan penerimaan kas berdasarkan metode pembayaran hari ini
/// (Tunai, QRIS, Transfer/Debit) dengan progress bar proporsional.
class TabletPaymentMethodsCard extends ConsumerWidget {
  const TabletPaymentMethodsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recentTxAsync = ref.watch(recentTransactionsProvider);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x06000000),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: recentTxAsync.when(
        data: (transactions) => _buildContent(transactions),
        loading: () => const SizedBox(
          height: 180,
          child: Center(
            child: CircularProgressIndicator(
              color: AppColors.accent,
              strokeWidth: 2,
            ),
          ),
        ),
        error: (_, _) => SizedBox(
          height: 180,
          child: Center(
            child: Text(
              'Gagal memuat metode pembayaran',
              style: GoogleFonts.inter(color: AppColors.inkMuted),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContent(List<dynamic> transactions) {
    int cashTotal = 0;
    int qrisTotal = 0;
    int transferTotal = 0;

    for (final tx in transactions) {
      final method = (tx.paymentMethod as String).toLowerCase();
      final amount = (tx.totalAmount as num).toInt();
      if (method.contains('tunai') || method.contains('cash')) {
        cashTotal += amount;
      } else if (method.contains('qris')) {
        qrisTotal += amount;
      } else {
        transferTotal += amount;
      }
    }

    final total = cashTotal + qrisTotal + transferTotal;
    final cashPct = total > 0 ? (cashTotal / total * 100).round() : 0;
    final qrisPct = total > 0 ? (qrisTotal / total * 100).round() : 0;
    final transferPct = total > 0 ? (100 - cashPct - qrisPct).clamp(0, 100) : 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ─── Header: Title & Total Count ───
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Metode Pembayaran Hari Ini',
                    style: GoogleFonts.inter(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Distribusi penerimaan berdasarkan kas masuk',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      fontWeight: FontWeight.w400,
                      color: AppColors.inkMuted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.accentSurface,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                'Total ${transactions.length} Transaksi',
                style: GoogleFonts.inter(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.accent,
                ),
              ),
            ),
          ],
        ),

        const SizedBox(height: 20),

        // ─── Items List ───
        _buildMethodBar(
          title: 'Tunai (Cash)',
          amount: formatCurrency(cashTotal),
          percentage: cashPct,
          dotColor: AppColors.accent,
          barColor: AppColors.accent,
        ),

        const SizedBox(height: 14),

        _buildMethodBar(
          title: 'QRIS Dinamis',
          amount: formatCurrency(qrisTotal),
          percentage: qrisPct,
          dotColor: AppColors.accentLight,
          barColor: AppColors.accentLight,
        ),

        const SizedBox(height: 14),

        _buildMethodBar(
          title: 'Transfer Bank & Kartu Debit',
          amount: formatCurrency(transferTotal),
          percentage: transferPct,
          dotColor: AppColors.accentMuted,
          barColor: const Color(0xFFBEC8CE),
        ),
      ],
    );
  }

  Widget _buildMethodBar({
    required String title,
    required String amount,
    required int percentage,
    required Color dotColor,
    required Color barColor,
  }) {
    final progress = (percentage / 100.0).clamp(0.0, 1.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: dotColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      title,
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  amount,
                  style: GoogleFonts.inter(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w400,
                    color: AppColors.inkMuted,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '$percentage%',
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
              ],
            ),
          ],
        ),

        const SizedBox(height: 6),

        // Progress Track
        Container(
          height: 8,
          width: double.infinity,
          decoration: BoxDecoration(
            color: AppColors.surfaceMuted,
            borderRadius: BorderRadius.circular(4),
          ),
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: progress > 0 ? progress : 0.005,
            child: Container(
              decoration: BoxDecoration(
                color: barColor,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
