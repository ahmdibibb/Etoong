import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../models/financial_report.dart';

/// Banner rekonsiliasi.
///
/// Ditampilkan hanya ketika server menyatakan `balanced = false`. Setiap
/// pemeriksaan yang tidak cocok ditulis lengkap dengan angka ledger, angka
/// pembanding, dan selisihnya — tidak ada selisih yang disembunyikan atau
/// "diperbaiki" di klien.
class ReportReconciliationBanner extends StatelessWidget {
  final FinancialReconciliation reconciliation;

  const ReportReconciliationBanner({super.key, required this.reconciliation});

  static const Color _warning = Color(0xFFB45309);
  static const Color _warningSurface = Color(0xFFFFFBEB);
  static const Color _warningBorder = Color(0xFFFDE68A);

  @override
  Widget build(BuildContext context) {
    if (reconciliation.balanced) return const SizedBox.shrink();

    final failing = reconciliation.failingChecks;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: _warningSurface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _warningBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  size: 18,
                  color: _warning,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Rekonsiliasi belum seimbang',
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: _warning,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Angka di layar berasal dari ledger. Perbedaan berikut muncul '
              'saat ledger dibandingkan dengan tabel sumber; periksa sebelum '
              'memakai laporan ini.',
              style: GoogleFonts.inter(
                fontSize: 11.5,
                color: const Color(0xFF78350F),
                height: 1.35,
              ),
            ),
            const SizedBox(height: 10),
            for (final check in failing) ...[
              _CheckRow(check: check),
              const SizedBox(height: 6),
            ],
          ],
        ),
      ),
    );
  }
}

class _CheckRow extends StatelessWidget {
  const _CheckRow({required this.check});

  final FinancialReconciliationCheck check;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: ReportReconciliationBanner._warningBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            check.label,
            style: GoogleFonts.inter(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Ledger ${formatSigned(check.ledger)} · pembanding '
            '${formatSigned(check.comparison)} · selisih '
            '${formatSigned(check.difference)}',
            style: GoogleFonts.inter(
              fontSize: 11,
              color: const Color(0xFF78350F),
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }

  /// Format ribuan sederhana tanpa simbol mata uang, supaya baris pembanding
  /// tetap terbaca pada layar sempit.
  static String formatSigned(int value) {
    final negative = value < 0;
    final digits = value.abs().toString();
    final buffer = StringBuffer();
    for (var index = 0; index < digits.length; index++) {
      if (index > 0 && (digits.length - index) % 3 == 0) buffer.write('.');
      buffer.write(digits[index]);
    }
    return '${negative ? '−' : ''}$buffer';
  }
}
