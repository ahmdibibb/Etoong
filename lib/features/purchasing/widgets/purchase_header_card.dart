import 'package:flutter/material.dart';
import '../../../config/app_theme.dart';
import '../../../utils/currency_formatter.dart';
import '../../../utils/date_format.dart';
import '../models/purchase_invoice.dart';

class PurchaseHeaderCard extends StatelessWidget {
  const PurchaseHeaderCard({super.key, required this.invoice});

  final PurchaseInvoice invoice;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  invoice.invoiceNumber,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppColors.accentSurface,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  invoice.statusLabel,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.accent,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            invoice.supplier?.name ?? 'Pemasok',
            style: const TextStyle(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _kv(
                  'Tanggal',
                  AppDateFormat.dateShortId.format(invoice.invoiceDate),
                ),
              ),
              Expanded(
                child: _kv(
                  'Jatuh tempo',
                  invoice.dueDate == null
                      ? '-'
                      : AppDateFormat.dateShortId.format(invoice.dueDate!),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _kv(
                  'Total',
                  CurrencyFormatter.format(invoice.totalAmount),
                ),
              ),
              Expanded(
                child: _kv(
                  'Diterima',
                  '${invoice.receivedUnitCount}/${invoice.orderedUnitCount} unit',
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: invoice.receivedProgress,
              minHeight: 6,
              backgroundColor: AppColors.surfaceLight,
              color: AppColors.accent,
            ),
          ),
          if (invoice.cancelReason != null) ...[
            const SizedBox(height: 12),
            Text(
              'Dibatalkan: ${invoice.cancelReason}',
              style: const TextStyle(fontSize: 12, color: AppColors.error),
            ),
          ],
        ],
      ),
    );
  }

  Widget _kv(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
      ],
    );
  }
}
