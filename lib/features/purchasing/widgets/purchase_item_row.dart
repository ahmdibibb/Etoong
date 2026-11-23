import 'package:flutter/material.dart';
import '../../../config/app_theme.dart';
import '../../../utils/currency_formatter.dart';
import '../models/purchase_invoice_item.dart';

class PurchaseItemRow extends StatelessWidget {
  const PurchaseItemRow({super.key, required this.item});

  final PurchaseInvoiceItem item;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.productName ?? 'Produk',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${item.quantity} × ${CurrencyFormatter.format(item.unitCost)}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                CurrencyFormatter.format(item.subtotal),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 2),
              Text(
                item.isFullyReceived
                    ? 'Diterima penuh'
                    : 'Sisa ${item.outstanding}',
                style: TextStyle(
                  fontSize: 11,
                  color: item.isFullyReceived
                      ? AppColors.success
                      : AppColors.warning,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
