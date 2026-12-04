import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';
import '../../../utils/currency_formatter.dart';
import '../../../utils/date_format.dart';
import '../../../widgets/app_badge.dart';
import '../models/daily_expense.dart';
import 'rekap_kas_fund_source_badge.dart';

/// Baris pengeluaran datar dengan pemisah hairline, nominal `priceMd tnum` rata
/// kanan, badge kategori `AppBadge`, dan geser-hapus saat tidak terkunci.
class RekapKasExpenseTile extends StatelessWidget {
  const RekapKasExpenseTile._({
    required this.expense,
    required this.locked,
    required this.onDelete,
    required this.showBottomDivider,
  });

  // Keep the keyed Dismissible at the list-child level so reordering preserves
  // its swipe state.
  static Widget buildItem({
    required DailyExpense expense,
    required bool locked,
    required Future<bool?> Function() onDelete,
    bool showBottomDivider = false,
  }) {
    final tile = RekapKasExpenseTile._(
      expense: expense,
      locked: locked,
      onDelete: onDelete,
      showBottomDivider: showBottomDivider,
    );

    if (locked) return tile;

    return Dismissible(
      key: Key(expense.id),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) => onDelete(),
      background: Container(
        padding: const EdgeInsets.only(right: 20),
        color: AppColors.error,
        alignment: Alignment.centerRight,
        child: const Icon(Icons.delete_outline_rounded, color: AppColors.onPrimary),
      ),
      child: tile,
    );
  }

  final DailyExpense expense;
  final bool locked;
  final Future<bool?> Function() onDelete;
  final bool showBottomDivider;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final timeStr = AppDateFormat.timeHm.format(expense.createdAt);
    final iconEmoji = expense.categoryIcon ?? '📦';
    final description = expense.description?.trim() ?? '';
    final fundNote = expense.fundSourceNote?.trim() ?? '';

    final emojiBox = Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
      ),
      alignment: Alignment.center,
      child: Text(iconEmoji, style: const TextStyle(fontSize: 19)),
    );

    final categoryBadge = AppBadge(
      label: expense.categoryName ?? 'Pengeluaran Umum',
      tone: AppBadgeTone.info,
      compact: true,
    );

    final metadataWrap = Wrap(
      spacing: 6,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          'Pukul $timeStr WIB',
          style: (textTheme.bodySmall ?? const TextStyle(fontSize: 12))
              .copyWith(color: AppColors.textSecondary)
              .tnum,
        ),
        RekapKasFundSourceBadge(expense: expense),
        if (fundNote.isNotEmpty)
          Text(
            fundNote,
            style: (textTheme.bodySmall ?? const TextStyle(fontSize: 12))
                .copyWith(color: AppColors.textSecondary),
          ),
      ],
    );

    final amountWidget = Text(
      '- ${formatCurrency(expense.amount)}',
      textAlign: TextAlign.right,
      style: AppTextStyles.priceMd.copyWith(color: AppColors.error),
    );

    final deleteButton = locked
        ? null
        : IconButton(
            icon: const Icon(
              Icons.delete_outline_rounded,
              size: 20,
              color: AppColors.textSecondary,
            ),
            onPressed: onDelete,
            tooltip: 'Hapus Pengeluaran',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          );

    return DecoratedBox(
      decoration: const BoxDecoration(color: AppColors.surface),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final stackAmount = constraints.maxWidth < 340 && scale >= 1.5;
                if (stackAmount) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          emojiBox,
                          const SizedBox(width: 12),
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: categoryBadge,
                            ),
                          ),
                          ?deleteButton,
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (description.isNotEmpty) ...[
                        Text(
                          description,
                          style: (textTheme.bodyMedium ??
                                  const TextStyle(fontSize: 14))
                              .copyWith(color: AppColors.textPrimary),
                        ),
                        const SizedBox(height: 4),
                      ],
                      metadataWrap,
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerRight,
                        child: amountWidget,
                      ),
                    ],
                  );
                }

                return Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    emojiBox,
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          categoryBadge,
                          if (description.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              description,
                              style: (textTheme.bodyMedium ??
                                      const TextStyle(fontSize: 14))
                                  .copyWith(color: AppColors.textPrimary),
                            ),
                          ],
                          const SizedBox(height: 4),
                          metadataWrap,
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: amountWidget,
                      ),
                    ),
                    if (deleteButton != null) ...[
                      const SizedBox(width: 4),
                      deleteButton,
                    ],
                  ],
                );
              },
            ),
          ),
          if (showBottomDivider)
            const Divider(height: 1, thickness: 1, color: AppColors.border),
        ],
      ),
    );
  }
}
