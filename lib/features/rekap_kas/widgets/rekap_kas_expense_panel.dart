import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';
import '../models/daily_expense.dart';
import '../models/daily_summary.dart';
import 'rekap_kas_empty_expenses.dart';
import 'rekap_kas_expense_header.dart';
import 'rekap_kas_expense_tile.dart';

class RekapKasExpensePanel extends StatelessWidget {
  const RekapKasExpensePanel({
    super.key,
    required this.summary,
    required this.isToday,
    required this.canDelete,
    required this.canRecord,
    required this.onAdd,
    required this.onDelete,
    this.showEmptyCta = false,
  });

  final DailySummary summary;
  final bool isToday;
  final bool canDelete;
  final bool canRecord;
  final VoidCallback onAdd;
  final Future<bool?> Function(DailyExpense) onDelete;
  final bool showEmptyCta;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: AppColors.cardDecoration(radius: AppTheme.radiusLg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: RekapKasExpenseHeader(
              summary: summary,
              isToday: isToday,
            ),
          ),
          const Divider(height: 1, thickness: 1, color: AppColors.border),
          Expanded(
            child: summary.expenses.isEmpty
                ? ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      RekapKasEmptyExpenses(
                        isToday: isToday,
                        canRecord: canRecord,
                        showAddCta: showEmptyCta,
                        onAdd: onAdd,
                      ),
                    ],
                  )
                : ListView(
                    padding: EdgeInsets.zero,
                    children: [
                      for (var i = 0; i < summary.expenses.length; i++)
                        RekapKasExpenseTile.buildItem(
                          expense: summary.expenses[i],
                          locked: summary.isLocked || !canDelete,
                          onDelete: () => onDelete(summary.expenses[i]),
                          showBottomDivider: i < summary.expenses.length - 1,
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
