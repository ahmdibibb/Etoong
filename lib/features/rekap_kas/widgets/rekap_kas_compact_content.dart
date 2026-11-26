import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/daily_expense.dart';
import 'rekap_kas_empty_views.dart';
import 'rekap_kas_expense_tile.dart';

class RekapKasCompactContent extends StatelessWidget {
  const RekapKasCompactContent({
    super.key,
    required this.expenses,
    required this.onRefresh,
    required this.onAdd,
    required this.onDelete,
    this.notice,
  });

  final List<DailyExpense> expenses;
  final RefreshCallback onRefresh;
  final VoidCallback? onAdd;
  final Widget? notice;
  final Future<bool?> Function(DailyExpense) onDelete;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: const Color(0xFF0F172A),
      backgroundColor: Colors.white,
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          ?notice,
          SizedBox(
            child: FilledButton.icon(
              onPressed: onAdd,
              style: FilledButton.styleFrom(
                minimumSize: const Size(48, 48),
                backgroundColor: const Color(0xFF0F172A),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(
                'Catat Pengeluaran',
                style: GoogleFonts.inter(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            '${expenses.length} pengeluaran hari ini',
            style: GoogleFonts.inter(
              fontSize: 12,
              color: const Color(0xFF64748B),
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 10),
          if (expenses.isEmpty)
            const RekapKasCompactEmptyState()
          else
            ...expenses.map(
              (e) => RekapKasExpenseTile.buildItem(
                expense: e,
                locked: true,
                onDelete: () => onDelete(e),
              ),
            ),
        ],
      ),
    );
  }
}
