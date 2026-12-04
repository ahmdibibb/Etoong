import 'package:flutter/material.dart';
import '../../../config/app_theme.dart';
import '../../../utils/date_format.dart';
import '../models/goods_receipt.dart';

class PurchaseReceiptCard extends StatelessWidget {
  const PurchaseReceiptCard({
    super.key,
    required this.receipt,
    required this.canReverse,
    required this.onReverse,
  });

  final GoodsReceipt receipt;
  final bool canReverse;
  final VoidCallback onReverse;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  receipt.receiptNumber,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              Text(
                receipt.statusLabel,
                style: TextStyle(
                  fontSize: 11,
                  color: receipt.isPosted ? AppColors.success : AppColors.error,
                ),
              ),
              if (receipt.isPosted && canReverse)
                IconButton(
                  tooltip: 'Batalkan penerimaan',
                  icon: const Icon(Icons.undo, size: 18),
                  onPressed: onReverse,
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            AppDateFormat.dateTimeShortId.format(receipt.receivedAt),
            style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 4),
          Text(
            '${receipt.totalUnits} unit diterima',
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
          if (receipt.reversalReason != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Dibatalkan: ${receipt.reversalReason}',
                style: const TextStyle(fontSize: 11, color: AppColors.error),
              ),
            ),
        ],
      ),
    );
  }
}
