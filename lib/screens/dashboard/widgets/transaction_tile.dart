import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../models/transaction.dart';
import '../../../utils/currency_formatter.dart';
import '../../../config/app_constants.dart';
import '../../../utils/date_format.dart';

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

    // Method Badge Colors
    final Color badgeBg = isCash
        ? const Color(0xFFF1F5F9)
        : (isQris
              ? const Color(0xFFDCFCE7)
              : (isTransfer
                    ? const Color(0xFFDBEAFE)
                    : const Color(0xFFFEF3C7)));

    final Color badgeText = isCash
        ? const Color(0xFF334155)
        : (isQris
              ? const Color(0xFF15803D)
              : (isTransfer
                    ? const Color(0xFF1D4ED8)
                    : const Color(0xFFB45309)));

    // Dynamic Icon
    final IconData methodIcon = isCash
        ? Icons.payments_rounded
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
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: Icon(
                  methodIcon,
                  size: 18,
                  color: const Color(0xFF334155),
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
                        color: const Color(0xFF0F172A),
                        height: 1.2,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${AppDateFormat.timeHm.format(transaction.createdAt.toLocal())} WIB • $itemCount item',
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w400,
                        color: const Color(0xFF64748B),
                      ),
                    ),
                    if (transaction.isVoided) ...[
                      const SizedBox(height: 4),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.cancel_outlined,
                            size: 12,
                            color: Color(0xFFB91C1C),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Dibatalkan',
                            style: GoogleFonts.inter(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFFB91C1C),
                            ),
                          ),
                        ],
                      ),
                    ],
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
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: transaction.isVoided
                    ? const Color(0xFF94A3B8)
                    : const Color(0xFF0F172A),
                decoration: transaction.isVoided
                    ? TextDecoration.lineThrough
                    : null,
              ),
            ),
            const SizedBox(height: 3),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
              decoration: BoxDecoration(
                color: badgeBg,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                statusLabel,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: badgeText,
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
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE2E8F0)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x05000000),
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
