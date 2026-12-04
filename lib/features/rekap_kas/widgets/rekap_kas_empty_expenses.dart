import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';

/// Kondisi kosong daftar pengeluaran pada mode penuh.
/// CTA hanya ditampilkan bila [showAddCta] bernilai `true` (misalnya di HP
/// ketika tombol header "Catat Pengeluaran" tidak terlihat).
class RekapKasEmptyExpenses extends StatelessWidget {
  const RekapKasEmptyExpenses({
    super.key,
    required this.isToday,
    required this.canRecord,
    required this.onAdd,
    this.showAddCta = true,
  });

  final bool isToday;
  final bool canRecord;
  final VoidCallback onAdd;
  final bool showAddCta;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
      decoration: AppColors.cardDecoration(radius: AppTheme.radiusLg),
      alignment: Alignment.center,
      child: Column(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: AppColors.surfaceMuted,
              borderRadius: BorderRadius.circular(AppTheme.radiusLg),
            ),
            child: const Icon(
              Icons.receipt_long_outlined,
              size: 24,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Belum Ada Pengeluaran',
            textAlign: TextAlign.center,
            style: (textTheme.titleMedium ?? const TextStyle(fontSize: 15))
                .copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
          ),
          const SizedBox(height: 4),
          Text(
            isToday
                ? 'Biaya operasional seperti belanja bahan, listrik, atau bensin dapat dicatat di sini.'
                : 'Tidak ada catatan pengeluaran operasional pada tanggal ini.',
            textAlign: TextAlign.center,
            style: (textTheme.bodySmall ?? const TextStyle(fontSize: 12))
                .copyWith(color: AppColors.textSecondary, height: 1.4),
          ),
          if (isToday && canRecord && showAddCta) ...[
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Catat Pengeluaran'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(48, 48),
                backgroundColor: AppColors.primary,
                foregroundColor: AppColors.onPrimary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
