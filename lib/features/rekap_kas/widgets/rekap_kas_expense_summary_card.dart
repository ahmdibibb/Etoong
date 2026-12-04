import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';
import '../../../utils/currency_formatter.dart';
import '../../../widgets/app_kpi_strip.dart';
import '../models/daily_summary.dart';

/// Strip ringkasan total pengeluaran beserta pecahan uang laci dan di luar laci.
class RekapKasExpenseSummaryCard extends StatelessWidget {
  const RekapKasExpenseSummaryCard({super.key, required this.summary});

  final DailySummary summary;

  @override
  Widget build(BuildContext context) {
    return AppKpiStrip(
      useLargeValue: true,
      items: [
        AppKpiItem(
          label: 'TOTAL PENGELUARAN',
          value: formatCurrency(summary.totalExpenses),
          subtitle: '${summary.expenses.length} pengeluaran tercatat',
          icon: Icons.receipt_long_outlined,
          iconColor: AppColors.primary,
          iconBackgroundColor: AppColors.accentSurface,
        ),
        AppKpiItem(
          label: 'Uang laci',
          value: formatCurrency(summary.drawerExpenses),
          icon: Icons.point_of_sale_outlined,
          iconColor: AppColors.onWarningSurface,
          iconBackgroundColor: AppColors.warningSurface,
        ),
        AppKpiItem(
          label: 'Di luar laci',
          value: formatCurrency(summary.nonDrawerExpenses),
          icon: Icons.account_balance_wallet_outlined,
          iconColor: AppColors.info,
          iconBackgroundColor: AppColors.infoSurface,
        ),
      ],
    );
  }
}
