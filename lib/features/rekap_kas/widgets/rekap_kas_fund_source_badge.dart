import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/daily_expense.dart';

/// Badge sumber dana ("Uang laci" / "Di luar laci") pada baris pengeluaran.
class RekapKasFundSourceBadge extends StatelessWidget {
  const RekapKasFundSourceBadge({super.key, required this.expense});

  final DailyExpense expense;

  @override
  Widget build(BuildContext context) {
    final isDrawer = expense.isDrawerFund;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: isDrawer ? const Color(0xFFFEF3C7) : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        expense.fundSourceLabel,
        style: GoogleFonts.inter(
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          color: isDrawer ? const Color(0xFF92400E) : const Color(0xFF475569),
        ),
      ),
    );
  }
}
