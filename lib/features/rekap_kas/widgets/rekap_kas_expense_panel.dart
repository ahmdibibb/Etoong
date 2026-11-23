import 'package:flutter/material.dart';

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
  });

  final DailySummary summary;
  final bool isToday;
  final bool canDelete;
  final bool canRecord;
  final VoidCallback onAdd;
  final Future<bool?> Function(DailyExpense) onDelete;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 8, 4),
            child: RekapKasExpenseHeader(
              summary: summary,
              isToday: isToday,
              showAddButton: canRecord,
              onAdd: onAdd,
            ),
          ),
          const Divider(height: 1, color: Color(0xFFE2E8F0)),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              children: summary.expenses.isEmpty
                  ? [
                      RekapKasEmptyExpenses(
                        isToday: isToday,
                        canRecord: canRecord,
                        onAdd: onAdd,
                      ),
                    ]
                  : summary.expenses
                        .map(
                          (e) => RekapKasExpenseTile.buildItem(
                            expense: e,
                            locked: summary.isLocked || !canDelete,
                            onDelete: () => onDelete(e),
                          ),
                        )
                        .toList(),
            ),
          ),
        ],
      ),
    );
  }
}
