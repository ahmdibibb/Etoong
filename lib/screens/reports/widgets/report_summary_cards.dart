import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../models/financial_report.dart';
import '../../../utils/currency_formatter.dart';

/// Kartu ringkasan laporan.
///
/// Seluruh angka berasal dari [FinancialReportTotals] yang dihitung server,
/// bukan hasil penjumlahan ulang di perangkat. Definisi angka mengikuti
/// `docs/M2C_M3_FINANCIAL_LEDGER_PLAN.md`: penjualan bersih tanpa pajak,
/// pajak adalah kewajiban, dan hasil operasional = penjualan − pengeluaran.
class ReportSummaryCards extends StatelessWidget {
  final FinancialReport report;

  const ReportSummaryCards({super.key, required this.report});

  static const Color _border = Color(0xFFE2E8F0);
  static const Color _textPrimary = Color(0xFF0F172A);
  static const Color _textSecondary = Color(0xFF475569);
  static const Color _textMuted = Color(0xFF64748B);
  static const Color _greenSuccess = Color(0xFF15803D);
  static const Color _greenSurface = Color(0xFFDCFCE7);
  static const Color _redDanger = Color(0xFFB91C1C);
  static const Color _redSurface = Color(0xFFFEE2E2);

  @override
  Widget build(BuildContext context) {
    final totals = report.totals;
    final isSurplus = totals.operatingResult >= 0;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ─── 1. Hero: hasil operasional ───
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _border),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x060F172A),
                  blurRadius: 12,
                  offset: Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        'Hasil Operasional',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: _textSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Badge tidak boleh mendorong label keluar layar pada text
                    // scale 2.0; ia yang mengecil lebih dulu.
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: _StatusBadge(
                          isPositive: isSurplus,
                          positiveLabel: 'Surplus',
                          negativeLabel: 'Defisit',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    formatCurrency(totals.operatingResult),
                    style: GoogleFonts.inter(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: _textPrimary,
                      letterSpacing: -0.6,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Penjualan bersih dikurangi pengeluaran operasional',
                  style: GoogleFonts.inter(
                    fontSize: 11.5,
                    color: _textMuted,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 14),
                const Divider(height: 1, color: Color(0xFFF1F5F9)),
                const SizedBox(height: 14),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _AmountBlock(
                        label: 'Penjualan bersih',
                        value: totals.netSales,
                        icon: Icons.arrow_downward_rounded,
                        iconColor: _greenSuccess,
                        iconBg: _greenSurface,
                      ),
                    ),
                    Container(
                      width: 1,
                      height: 40,
                      color: const Color(0xFFE2E8F0),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: _AmountBlock(
                        label: 'Pengeluaran',
                        value: totals.expenses,
                        icon: Icons.arrow_upward_rounded,
                        iconColor: _redDanger,
                        iconBg: _redSurface,
                        valueColor: totals.expenses > 0 ? _redDanger : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Divider(height: 1, color: Color(0xFFF1F5F9)),
                const SizedBox(height: 12),
                _InfoRow(
                  label: 'Pajak (kewajiban, bukan pendapatan)',
                  value: formatCurrency(totals.tax),
                ),
                const SizedBox(height: 4),
                _InfoRow(
                  label: 'Penerimaan bruto termasuk pajak',
                  value: formatCurrency(totals.grossReceipts),
                ),
                const SizedBox(height: 4),
                _InfoRow(
                  label: 'Diskon transaksi',
                  value: formatCurrency(totals.discounts),
                ),
                const SizedBox(height: 4),
                _InfoRow(
                  label: 'Sisa kas tunai',
                  value: formatCurrency(totals.cashRemaining),
                ),
                const SizedBox(height: 6),
                Text(
                  'Sisa kas tunai hanya menghitung penjualan tunai dikurangi '
                  'pengeluaran laci. Hasil operasional menghitung seluruh '
                  'penjualan bersih dan pengeluaran.',
                  style: GoogleFonts.inter(
                    fontSize: 10.5,
                    color: _textMuted,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // ─── 2. Metrik operasional ───
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _MetricTile(
                  title: 'Total transaksi',
                  value: '${totals.transactionCount}',
                  subtitle: 'Nota tercatat',
                  icon: Icons.receipt_long_rounded,
                  iconColor: const Color(0xFF0369A1),
                  iconBg: const Color(0xFFF0F9FF),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MetricTile(
                  title: 'Rata-rata nota',
                  value: formatCurrency(totals.averageTicket),
                  subtitle: 'Nilai per nota',
                  icon: Icons.point_of_sale_rounded,
                  iconColor: const Color(0xFF4338CA),
                  iconBg: const Color(0xFFEEF2FF),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _MetricTile(
                  title: 'Produk terjual',
                  value: '${totals.productQuantity}',
                  subtitle: 'Item barang',
                  icon: Icons.inventory_2_outlined,
                  iconColor: const Color(0xFF0F766E),
                  iconBg: const Color(0xFFF0FDFA),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MetricTile(
                  title: 'Transaksi void',
                  value: '${totals.voidedCount}',
                  subtitle: totals.voidedCount > 0
                      ? formatCurrency(totals.voidedAmount)
                      : 'Tidak ada void',
                  icon: Icons.cancel_outlined,
                  iconColor: _redDanger,
                  iconBg: _redSurface,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Lencana status dengan ikon + teks, bukan warna saja.
class _StatusBadge extends StatelessWidget {
  const _StatusBadge({
    required this.isPositive,
    required this.positiveLabel,
    required this.negativeLabel,
  });

  final bool isPositive;
  final String positiveLabel;
  final String negativeLabel;

  @override
  Widget build(BuildContext context) {
    final color = isPositive ? ReportSummaryCards._greenSuccess : ReportSummaryCards._redDanger;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: isPositive
            ? ReportSummaryCards._greenSurface
            : ReportSummaryCards._redSurface,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isPositive ? Icons.trending_up_rounded : Icons.trending_down_rounded,
            size: 13,
            color: color,
          ),
          const SizedBox(width: 4),
          Text(
            isPositive ? positiveLabel : negativeLabel,
            style: GoogleFonts.inter(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _AmountBlock extends StatelessWidget {
  const _AmountBlock({
    required this.label,
    required this.value,
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    this.valueColor,
  });

  final String label;
  final int value;
  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Icon(icon, size: 13, color: iconColor),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  color: ReportSummaryCards._textSecondary,
                  height: 1.2,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            formatCurrency(value),
            style: GoogleFonts.inter(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: valueColor ?? ReportSummaryCards._textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 11.5,
              color: ReportSummaryCards._textSecondary,
              height: 1.3,
            ),
          ),
        ),
        const SizedBox(width: 10),
        // Nominal besar (ratusan juta) pada text scale 2.0 tidak muat sebagai
        // teks bebas; dikecilkan agar tetap utuh, bukan terpotong.
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: GoogleFonts.inter(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: ReportSummaryCards._textPrimary,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.iconColor,
    required this.iconBg,
  });

  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color iconColor;
  final Color iconBg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: ReportSummaryCards._border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x040F172A),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: ReportSummaryCards._textSecondary,
                    height: 1.2,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(icon, size: 14, color: iconColor),
              ),
            ],
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: GoogleFonts.inter(
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
                color: ReportSummaryCards._textPrimary,
                letterSpacing: -0.2,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.inter(
              fontSize: 10.5,
              fontWeight: FontWeight.w500,
              color: ReportSummaryCards._textMuted,
              height: 1.2,
            ),
          ),
        ],
      ),
    );
  }
}
