import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../utils/currency_formatter.dart';
import '../../../utils/date_format.dart';
import '../models/daily_expense.dart';
import 'rekap_kas_fund_source_badge.dart';

/// Baris pengeluaran, dengan geser-hapus saat tidak terkunci.
class RekapKasExpenseTile extends StatelessWidget {
  const RekapKasExpenseTile._({
    required this.expense,
    required this.locked,
    required this.onDelete,
  });

  // Keep the keyed Dismissible at the list-child level so reordering preserves
  // its swipe state.
  static Widget buildItem({
    required DailyExpense expense,
    required bool locked,
    required Future<bool?> Function() onDelete,
  }) {
    final tile = RekapKasExpenseTile._(
      expense: expense,
      locked: locked,
      onDelete: onDelete,
    );

    if (locked) return tile;

    return Dismissible(
      key: Key(expense.id),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) => onDelete(),
      background: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.only(right: 20),
        decoration: BoxDecoration(
          color: const Color(0xFFEF4444),
          borderRadius: BorderRadius.circular(12),
        ),
        alignment: Alignment.centerRight,
        child: const Icon(Icons.delete_outline_rounded, color: Colors.white),
      ),
      child: tile,
    );
  }

  final DailyExpense expense;
  final bool locked;
  final Future<bool?> Function() onDelete;

  @override
  Widget build(BuildContext context) {
    final timeStr = AppDateFormat.timeHm.format(expense.createdAt);
    final iconEmoji = expense.categoryIcon ?? '📦';

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          // Emoji avatar box
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: Text(iconEmoji, style: const TextStyle(fontSize: 20)),
          ),
          const SizedBox(width: 12),
          // Info
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  expense.categoryName ?? 'Pengeluaran Umum',
                  style: GoogleFonts.inter(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF0F172A),
                  ),
                ),
                if (expense.description != null &&
                    expense.description!.trim().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    expense.description!.trim(),
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      color: const Color(0xFF64748B),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                const SizedBox(height: 2),
                Wrap(
                  spacing: 6,
                  runSpacing: 2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Pukul $timeStr WIB',
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        color: const Color(0xFF94A3B8),
                      ),
                    ),
                    RekapKasFundSourceBadge(expense: expense),
                    if (expense.fundSourceNote?.trim().isNotEmpty == true)
                      Text(
                        expense.fundSourceNote!.trim(),
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          color: const Color(0xFF64748B),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          // Amount
          // Nominal boleh menyusut: dengan nominal puluhan juta dan text scale
          // besar, teks ini dulu mendorong baris melewati lebar kartu.
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                '- ${formatCurrency(expense.amount)}',
                maxLines: 1,
                style: GoogleFonts.inter(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFFEF4444),
                ),
              ),
            ),
          ),
          if (!locked) ...[
            const SizedBox(width: 4),
            IconButton(
              icon: const Icon(
                Icons.delete_outline_rounded,
                size: 19,
                color: Color(0xFF94A3B8),
              ),
              onPressed: onDelete,
              tooltip: 'Hapus Pengeluaran',
              constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
              padding: EdgeInsets.zero,
            ),
          ],
        ],
      ),
    );
  }
}
