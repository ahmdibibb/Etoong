import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../config/luxury_theme.dart';
import '../models/transaction.dart';

class TransactionTile extends StatelessWidget {
  final Transaction transaction;
  final VoidCallback? onTap;

  const TransactionTile({
    super.key,
    required this.transaction,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final dateFormat = DateFormat('dd MMM yyyy, HH:mm');
    final isCash = transaction.paymentMethod == 'Cash' || transaction.paymentMethod == 'Tunai';

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          vertical: 12,
          horizontal: 8,
        ),
        child: Row(
          children: [
            // Payment method icon
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: isCash ? LuxTheme.successDim : LuxTheme.infoDim,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                isCash ? Icons.payments_outlined : Icons.credit_card,
                size: 20,
                color: isCash ? LuxTheme.success : LuxTheme.info,
              ),
            ),
            const SizedBox(width: 14),
            // Invoice & date
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    transaction.invoiceNumber,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: LuxTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    dateFormat.format(transaction.createdAt.toLocal()),
                    style: const TextStyle(
                      fontSize: 12,
                      color: LuxTheme.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            // Amount
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  NumberFormat.currency(
                    locale: 'id',
                    symbol: 'Rp ',
                    decimalDigits: 0,
                  ).format(transaction.totalAmount),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: LuxTheme.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: isCash ? LuxTheme.successDim : LuxTheme.infoDim,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    isCash ? 'Tunai' : 'EDC',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: isCash ? LuxTheme.success : LuxTheme.info,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
