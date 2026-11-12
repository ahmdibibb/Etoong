import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../config/app_constants.dart';
import '../../../models/financial_report.dart';
import '../../../utils/currency_formatter.dart';

/// Rincian metode pembayaran dari ledger server.
///
/// Baris yang selalu tampil: Tunai, EDC, Transfer. Metode lain yang pernah
/// tercatat (data lama) ditambahkan apa adanya supaya angka tidak hilang dari
/// laporan. Nominal yang ditampilkan adalah penerimaan bruto per metode,
/// termasuk pajak; penjualan bersih dan pajak tetap dipisah di baris kecil.
class ReportPaymentMethods extends StatelessWidget {
  final FinancialReport report;

  const ReportPaymentMethods({super.key, required this.report});

  static const Color _border = Color(0xFFE2E8F0);
  static const Color _textPrimary = Color(0xFF0F172A);
  static const Color _textSecondary = Color(0xFF475569);
  static const Color _textMuted = Color(0xFF64748B);

  static const List<String> _canonicalMethods = [
    PaymentMethods.cashDb,
    PaymentMethods.edcDb,
    PaymentMethods.transferDb,
  ];

  @override
  Widget build(BuildContext context) {
    final rows = _rows();
    final totalGross = report.totals.grossReceipts;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  'Metode Pembayaran',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: _textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  '${report.totals.transactionCount} transaksi',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: _textMuted,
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
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _border),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x040F172A),
                  blurRadius: 8,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              children: [
                for (var index = 0; index < rows.length; index++) ...[
                  if (index > 0) const SizedBox(height: 16),
                  _MethodRow(
                    row: rows[index],
                    sharePercent: totalGross > 0
                        ? rows[index].gross / totalGross * 100
                        : 0,
                  ),
                ],
                const SizedBox(height: 14),
                const Divider(height: 1, color: Color(0xFFF1F5F9)),
                const SizedBox(height: 10),
                _SummaryRow(
                  label: 'Penerimaan bruto termasuk pajak',
                  value: formatCurrency(report.totals.grossReceipts),
                ),
                const SizedBox(height: 2),
                _SummaryRow(
                  label: 'Kas fisik dari ledger',
                  value: formatCurrency(report.totals.cashReceipts),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Tiga metode baku selalu ada (dengan nol bila tidak dipakai), ditambah
  /// metode lain yang benar-benar tercatat di ledger.
  List<FinancialPaymentMethodRow> _rows() {
    final rows = <FinancialPaymentMethodRow>[];
    final used = <String>{};

    for (final method in _canonicalMethods) {
      rows.add(report.paymentMethod(method));
      used.add(method.toLowerCase());
    }

    for (final row in report.paymentMethods) {
      final key = row.method.toLowerCase();
      if (used.contains(key)) continue;
      if (row.method.trim().isEmpty) continue;
      rows.add(row);
      used.add(key);
    }

    return rows;
  }
}

/// Baris label–nominal yang aman untuk text scale besar dan nominal panjang.
class _SummaryRow extends StatelessWidget {
  const _SummaryRow({required this.label, required this.value});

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
              color: ReportPaymentMethods._textSecondary,
              height: 1.3,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: GoogleFonts.inter(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: ReportPaymentMethods._textPrimary,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _MethodRow extends StatelessWidget {
  const _MethodRow({required this.row, required this.sharePercent});

  final FinancialPaymentMethodRow row;
  final double sharePercent;

  @override
  Widget build(BuildContext context) {
    final style = _styleFor(row.method);
    final progress = (sharePercent / 100).clamp(0.0, 1.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: style.background,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(style.icon, size: 17, color: style.foreground),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    style.label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: ReportPaymentMethods._textPrimary,
                    ),
                  ),
                  Text(
                    '${row.count} transaksi · net ${formatCurrency(row.netSales)}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      color: ReportPaymentMethods._textSecondary,
                      height: 1.25,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    formatCurrency(row.gross),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: GoogleFonts.inter(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: ReportPaymentMethods._textPrimary,
                    ),
                  ),
                  Text(
                    '${sharePercent.toStringAsFixed(0)}% dari penerimaan',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: style.foreground,
                      height: 1.25,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: Container(
            height: 5,
            width: double.infinity,
            color: const Color(0xFFF1F5F9),
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: progress,
              child: Container(
                decoration: BoxDecoration(
                  color: style.foreground,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  _MethodStyle _styleFor(String method) {
    switch (PaymentMethods.toUiLabel(method)) {
      case PaymentMethods.tunaiLabel:
        return const _MethodStyle(
          label: PaymentMethods.tunaiLabel,
          icon: Icons.payments_outlined,
          background: Color(0xFFDCFCE7),
          foreground: Color(0xFF15803D),
        );
      case PaymentMethods.edcLabel:
        return const _MethodStyle(
          label: PaymentMethods.edcLabel,
          icon: Icons.credit_card_rounded,
          background: Color(0xFFE0F2FE),
          foreground: Color(0xFF0369A1),
        );
      case PaymentMethods.transferLabel:
        return const _MethodStyle(
          label: PaymentMethods.transferLabel,
          icon: Icons.account_balance_outlined,
          background: Color(0xFFEEF2FF),
          foreground: Color(0xFF4338CA),
        );
      case PaymentMethods.qrisLabel:
        return const _MethodStyle(
          label: PaymentMethods.qrisLabel,
          icon: Icons.qr_code_2_rounded,
          background: Color(0xFFEEF2FF),
          foreground: Color(0xFF4338CA),
        );
      default:
        return _MethodStyle(
          label: method.trim().isEmpty ? 'Tidak diketahui' : method.trim(),
          icon: Icons.account_balance_wallet_outlined,
          background: const Color(0xFFF1F5F9),
          foreground: const Color(0xFF475569),
        );
    }
  }
}

class _MethodStyle {
  const _MethodStyle({
    required this.label,
    required this.icon,
    required this.background,
    required this.foreground,
  });

  final String label;
  final IconData icon;
  final Color background;
  final Color foreground;
}
