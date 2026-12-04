import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';

/// Kondisi kosong pada mode ringkas Kasir.
class RekapKasCompactEmptyState extends StatelessWidget {
  const RekapKasCompactEmptyState({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
      decoration: AppColors.cardDecoration(radius: AppTheme.radiusLg),
      alignment: Alignment.center,
      child: Column(
        children: [
          const Icon(
            Icons.receipt_long_outlined,
            size: 32,
            color: AppColors.textSecondary,
          ),
          const SizedBox(height: 10),
          Text(
            'Belum ada pengeluaran hari ini',
            textAlign: TextAlign.center,
            style: (textTheme.bodyMedium ?? const TextStyle(fontSize: 13))
                .copyWith(color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

/// Penolakan akses ke Rekap Kas.
class RekapKasNoAccessView extends StatelessWidget {
  const RekapKasNoAccessView({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: AppColors.bg,
      body: Center(child: Text('Anda tidak memiliki akses Rekap Kas.')),
    );
  }
}
