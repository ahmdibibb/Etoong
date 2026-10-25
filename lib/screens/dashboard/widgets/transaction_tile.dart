import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../../config/luxury_theme.dart';
import '../../../models/transaction.dart';
import '../../../utils/currency_formatter.dart';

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

    // Method Label
    final String statusLabel = isCash
        ? 'Tunai'
        : (isQris
              ? 'QRIS'
              : (isTransfer
                    ? 'Transfer'
                    : (isEdc ? 'EDC' : transaction.paymentMethod)));

    // Dynamic Icon
    final IconData methodIcon = isCash
        ? Icons.receipt_long_rounded
        : (isQris
              ? Icons.qr_code_scanner_rounded
              : (isTransfer
                    ? Icons.account_balance_rounded
                    : Icons.credit_card_rounded));

    // Calculate total items
    final int itemCount = transaction.items.isNotEmpty
        ? transaction.items.fold<int>(0, (sum, i) => sum + i.quantity)
        : 1;

    final content = Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        // Left: Icon + Invoice Info
        Expanded(
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.stitchChipBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: Icon(
                  methodIcon,
                  size: 20,
                  color: AppColors.stitchPrimary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      transaction.invoiceNumber,
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.stitchTextDark,
                        height: 1.2,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${DateFormat('HH:mm').format(transaction.createdAt.toLocal())} WIB • $itemCount item',
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w400,
                        color: AppColors.stitchTextMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),

        // Right: Amount + Method Pill Badge
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              formatCurrency(transaction.totalAmount),
              style: GoogleFonts.inter(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.stitchTextDark,
              ),
            ),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
              decoration: BoxDecoration(
                color: AppColors.stitchChipBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                statusLabel,
                style: GoogleFonts.inter(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: AppColors.stitchPrimary,
                ),
              ),
            ),
          ],
        ),
      ],
    );

    if (!isCard) {
      return content;
    }

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.stitchBorder),
          boxShadow: const [
            BoxShadow(
              color: Color(0x06000000),
              blurRadius: 8,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: content,
      ),
    );
  }
}
