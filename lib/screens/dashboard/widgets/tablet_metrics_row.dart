import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../config/app_theme.dart';
import '../../../config/permissions.dart';
import '../../../features/cash_shift/providers/cash_register_status_provider.dart';
import '../../../features/rekap_kas/providers/rekap_kas_providers.dart';
import '../../../providers/rbac_provider.dart';
import '../../../providers/transaction_provider.dart';
import '../../../utils/currency_formatter.dart';
import 'dashboard_cash_register_status.dart';
import 'sales_void_note.dart';

/// Key Metrics Row (4 Cards - Tablet Dashboard Style)
/// Menampilkan: Penjualan Bersih Hari Ini, Total Pengeluaran, Kas di Laci, dan
/// Rata-rata Transaksi.
///
/// Angka penjualan memakai definisi M3: penjualan bersih (subtotal − diskon,
/// tanpa pajak). Penerimaan bruto termasuk pajak ditulis sebagai keterangan
/// kecil supaya pembaca tidak menyamakan keduanya.
/// Adaptif terhadap lebar layar (2x2 pada tablet sempit/portrait, 4 kolom pada tablet lebar).
class TabletMetricsRow extends ConsumerWidget {
  const TabletMetricsRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final todayStatsAsync = ref.watch(todayStatsProvider);
    final todaySummaryAsync = ref.watch(todaySummaryProvider);
    final registerStatus = ref.watch(cashRegisterStatusProvider);
    final canReadOtherBalance = [
      Perm.shiftOpen,
      Perm.shiftClose,
      Perm.reportsView,
      Perm.shiftManage,
    ].any((permission) => canWidget(ref, permission));
    final expectedCash = switch (registerStatus.mode) {
      CashRegisterMode.open => registerStatus.shift?.expectedCash,
      CashRegisterMode.openByOther when canReadOtherBalance =>
        registerStatus.shift?.expectedCash,
      _ => null,
    };

    final todayStats = todayStatsAsync.asData?.value;
    final todayTotal = (todayStats?['total'] as num?)?.toInt();
    final todayGross = (todayStats?['gross'] as num?)?.toInt();
    final txCount = (todayStats?['count'] as num?)?.toInt();

    final dailySummary = todaySummaryAsync.when(
      data: (val) => val,
      loading: () => null,
      error: (e, s) => null,
    );
    final totalExpenses = dailySummary?.totalExpenses;
    final avgBasket = todayTotal != null && txCount != null && txCount > 0
        ? (todayTotal ~/ txCount)
        : null;

    final card1 = _MetricCard(
      title: 'Penjualan Bersih Hari Ini',
      amount: todayTotal == null ? '—' : formatCurrency(todayTotal),
      icon: Icons.trending_up_rounded,
      iconBg: AppColors.accentSurface,
      iconColor: AppColors.accent,
      bottomWidget: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            txCount == null
                ? 'Data belum tersedia'
                : todayGross == null
                ? '$txCount pesanan selesai'
                : '$txCount pesanan · bruto ${formatCurrency(todayGross)}',
            style: GoogleFonts.inter(fontSize: 12, color: AppColors.inkMuted),
          ),
          SalesVoidNote(stats: todayStats),
        ],
      ),
    );

    final card2 = _MetricCard(
      title: 'Total Pengeluaran',
      amount: totalExpenses == null ? '—' : formatCurrency(totalExpenses),
      icon: Icons.receipt_long_rounded,
      iconBg: AppColors.unpaidSurface,
      iconColor: AppColors.unpaid,
      bottomWidget: Text(
        'Belanja Bahan & Operasional',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: GoogleFonts.inter(fontSize: 12, color: AppColors.inkMuted),
      ),
    );

    final card3 = _MetricCard(
      title: 'Kas di Laci (Cash Drawer)',
      amount: expectedCash == null ? '—' : formatCurrency(expectedCash),
      amountColor: AppColors.accent,
      icon: Icons.savings_outlined,
      iconBg: AppColors.accentSurface,
      iconColor: const Color(0xFF006877),
      bottomWidget: Text(
        dashboardCashRegisterLabel(registerStatus),
        style: GoogleFonts.inter(fontSize: 12, color: AppColors.textSecondary),
      ),
    );

    final card4 = _MetricCard(
      title: 'Rata-rata Transaksi',
      amount: avgBasket == null ? '—' : formatCurrency(avgBasket),
      icon: Icons.calculate_outlined,
      iconBg: const Color(0xFFDAEAF8),
      iconColor: AppColors.accentLight,
      bottomWidget: Text(
        'Penjualan bersih ÷ jumlah nota',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: GoogleFonts.inter(fontSize: 12, color: AppColors.inkMuted),
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 380) {
          return Column(spacing: 14, children: [card1, card2, card3, card4]);
        }
        final largeText = MediaQuery.textScalerOf(context).scale(12) > 16;
        if (constraints.maxWidth < (largeText ? 1050 : 680)) {
          return Column(
            children: [
              Row(
                children: [
                  Expanded(child: card1),
                  const SizedBox(width: 14),
                  Expanded(child: card2),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(child: card3),
                  const SizedBox(width: 14),
                  Expanded(child: card4),
                ],
              ),
            ],
          );
        }

        // 4 in a row for full tablet landscape
        return Row(
          children: [
            Expanded(child: card1),
            const SizedBox(width: 14),
            Expanded(child: card2),
            const SizedBox(width: 14),
            Expanded(child: card3),
            const SizedBox(width: 14),
            Expanded(child: card4),
          ],
        );
      },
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
      width: double.infinity,
      padding: const EdgeInsets.all(16),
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
                  style: GoogleFonts.inter(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: AppColors.inkMuted,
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
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              amount,
              style: GoogleFonts.inter(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: amountColor ?? AppColors.ink,
                letterSpacing: -0.5,
              ),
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
