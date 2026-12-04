import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';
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
    final textTheme = Theme.of(context).textTheme;
    return RefreshIndicator(
      color: AppColors.primary,
      backgroundColor: AppColors.surface,
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(top: 8, bottom: 24),
        children: [
          if (notice != null) ...[notice!, const SizedBox(height: 12)],
          FilledButton.icon(
            onPressed: onAdd,
            style: FilledButton.styleFrom(
              minimumSize: const Size(48, 48),
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.onPrimary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppTheme.radiusMd),
              ),
            ),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Catat Pengeluaran'),
          ),
          const SizedBox(height: 16),
          Text(
            '${expenses.length} pengeluaran hari ini',
            style: (textTheme.bodySmall ?? const TextStyle(fontSize: 12))
                .copyWith(
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.w500,
                )
                .tnum,
          ),
          const SizedBox(height: 10),
          if (expenses.isEmpty)
            const RekapKasCompactEmptyState()
          else
            for (var i = 0; i < expenses.length; i++)
              RekapKasExpenseTile.buildItem(
                expense: expenses[i],
                locked: true,
                onDelete: () => onDelete(expenses[i]),
                showBottomDivider: i < expenses.length - 1,
              ),
        ],
      ),
    );
  }
}
