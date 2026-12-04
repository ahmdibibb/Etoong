import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';
import '../../../utils/currency_formatter.dart';

class SalesVoidNote extends StatelessWidget {
  const SalesVoidNote({super.key, required this.stats});

  final Map<String, dynamic>? stats;

  @override
  Widget build(BuildContext context) {
    final count = (stats?['voidedCount'] as num?)?.toInt() ?? 0;
    if (count <= 0) return const SizedBox.shrink();
    final amount = (stats?['voidedAmount'] as num?)?.toInt() ?? 0;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(
        'Termasuk pembatalan ${formatCurrency(amount)} ($count transaksi)',
        style: const TextStyle(
          fontSize: 12,
          color: AppColors.textSecondary,
        ).tnum,
      ),
    );
  }
}
