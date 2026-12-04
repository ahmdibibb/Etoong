import 'package:flutter/material.dart';

import '../../../config/app_constants.dart';
import '../../../config/app_theme.dart';
import '../../../models/transaction.dart';
import '../../../utils/currency_formatter.dart';
import '../../../utils/date_format.dart';
import '../../../widgets/app_badge.dart';

class TransactionTile extends StatelessWidget {
  final Transaction transaction;
  final VoidCallback? onTap;
  final bool isCard;

  const TransactionTile({
    super.key,
    required this.transaction,
    this.onTap,
    this.isCard = true,
  });

  @override
  Widget build(BuildContext context) {
    final methodLower = transaction.paymentMethod.toLowerCase();
    final isCash = methodLower == 'cash' || methodLower == 'tunai';
    final isQris = methodLower == 'qris';
    final isTransfer = methodLower == 'transfer';
    final isEdc =
        methodLower == 'edc' ||
        methodLower == 'card' ||
        methodLower.contains('mandiri') ||
        methodLower.contains('bca');

    final String statusLabel = isCash
        ? PaymentMethods.tunaiLabel
        : (isQris
              ? PaymentMethods.qrisLabel
              : (isTransfer
                    ? PaymentMethods.transferLabel
                    : (isEdc
                          ? PaymentMethods.edcLabel
                          : PaymentMethods.toUiLabel(
                              transaction.paymentMethod,
                            ))));

    final AppBadgeTone badgeTone = isCash
        ? AppBadgeTone.neutral
        : (isQris
              ? AppBadgeTone.success
              : (isTransfer ? AppBadgeTone.info : AppBadgeTone.warning));

    final IconData methodIcon = isCash
        ? Icons.payments_rounded
        : (isQris
              ? Icons.qr_code_scanner_rounded
              : (isTransfer
                    ? Icons.account_balance_rounded
                    : Icons.credit_card_rounded));

    final int itemCount = transaction.items.isNotEmpty
        ? transaction.items.fold<int>(0, (sum, i) => sum + i.quantity)
        : 1;
    final textTheme = Theme.of(context).textTheme;

    final invoice = Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: AppColors.surfaceMuted,
            borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          ),
          alignment: Alignment.center,
          child: Icon(methodIcon, size: 18, color: AppColors.primary),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                transaction.invoiceNumber,
                style: (textTheme.bodyMedium ?? const TextStyle(fontSize: 13))
                    .copyWith(
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    )
                    .tnum,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 3),
              Text(
                '${AppDateFormat.timeHm.format(transaction.createdAt.toLocal())} WIB • $itemCount item',
                style: (textTheme.bodySmall ?? const TextStyle(fontSize: 12))
                    .copyWith(color: AppColors.textSecondary)
                    .tnum,
              ),
              if (transaction.isVoided) ...[
                const SizedBox(height: 4),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.cancel_outlined,
                      size: 12,
                      color: AppColors.onErrorSurface,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Dibatalkan',
                      style: (textTheme.labelSmall ??
                              const TextStyle(fontSize: 11))
                          .copyWith(
                            fontWeight: FontWeight.w600,
                            color: AppColors.onErrorSurface,
                          ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );

    final amount = Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          formatCurrency(transaction.totalAmount),
          style: (textTheme.bodyMedium ?? const TextStyle(fontSize: 13.5))
              .copyWith(
                fontWeight: FontWeight.w700,
                color: transaction.isVoided
                    ? AppColors.textSecondary
                    : AppColors.textPrimary,
                decoration: transaction.isVoided
                    ? TextDecoration.lineThrough
                    : null,
              )
              .tnum,
        ),
        const SizedBox(height: 3),
        AppBadge(label: statusLabel, tone: badgeTone, compact: true),
      ],
    );

    // Pada skala teks besar, nominal turun ke baris sendiri agar baris invoice
    // tetap punya lebar untuk ikon dan keterangan.
    final content = MediaQuery.textScalerOf(context).scale(13) >= 26
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              invoice,
              const SizedBox(height: 8),
              Align(alignment: AlignmentDirectional.centerEnd, child: amount),
            ],
          )
        : Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(child: invoice),
              const SizedBox(width: 12),
              amount,
            ],
          );

    if (!isCard) {
      return content;
    }

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppTheme.radiusLg),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: AppColors.cardDecoration(radius: AppTheme.radiusLg),
        child: content,
      ),
    );
  }
}
