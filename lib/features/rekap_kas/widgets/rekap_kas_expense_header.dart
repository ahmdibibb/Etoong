import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';
import '../../../utils/date_format.dart';
import '../../../widgets/app_badge.dart';
import '../models/daily_summary.dart';

/// Judul bagian pengeluaran beserta badge jumlah item.
class RekapKasExpenseHeader extends StatelessWidget {
  const RekapKasExpenseHeader({
    super.key,
    required this.summary,
    required this.isToday,
    this.showAddButton = false,
    this.onAdd,
  });

  final DailySummary summary;
  final bool isToday;
  final bool showAddButton;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        // Judul boleh menyusut: di panel tablet lebarnya hanya setengah layar.
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Pengeluaran Operasional',
                style: (textTheme.titleMedium ?? const TextStyle(fontSize: 15))
                    .copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
              ),
              const SizedBox(height: 2),
              Text(
                isToday
                    ? 'Pengeluaran hari ini yang mengurangi saldo kas'
                    : 'Pengeluaran tanggal ${AppDateFormat.dateLongId.format(summary.date)}',
                style: (textTheme.bodySmall ?? const TextStyle(fontSize: 12))
                    .copyWith(color: AppColors.textSecondary),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        AppBadge(
          label: '${summary.expenses.length} Item',
          tone: AppBadgeTone.neutral,
          compact: true,
        ),
      ],
    );
  }
}
