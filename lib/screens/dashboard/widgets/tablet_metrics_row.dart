import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/app_theme.dart';
import '../../../config/permissions.dart';
import '../../../features/cash_shift/providers/cash_register_status_provider.dart';
import '../../../features/rekap_kas/providers/rekap_kas_providers.dart';
import '../../../providers/rbac_provider.dart';
import '../../../providers/transaction_provider.dart';
import '../../../utils/currency_formatter.dart';
import '../../../widgets/app_kpi_strip.dart';
import 'sales_void_note.dart';

/// Strip 4 metrik utama pada Dashboard tablet (`AppKpiStrip`).
class TabletMetricsRow extends ConsumerWidget {
  const TabletMetricsRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final todayStatsAsync = ref.watch(todayStatsProvider);
    final todaySummaryAsync = ref.watch(todaySummaryProvider);
    final registerStatus = ref.watch(cashRegisterStatusProvider);
    final canReadOtherBalance = [
      Perm.shiftOpen,
      Perm.shiftClose,
      Perm.reportsView,
      Perm.shiftManage,
    ].any((permission) => canWidget(ref, permission));
    final expectedCash = switch (registerStatus.mode) {
      CashRegisterMode.open => registerStatus.shift?.expectedCash,
      CashRegisterMode.openByOther when canReadOtherBalance =>
        registerStatus.shift?.expectedCash,
      _ => null,
    };

    final todayStats = todayStatsAsync.asData?.value;
    final todayTotal = (todayStats?['total'] as num?)?.toInt();
    final todayGross = (todayStats?['gross'] as num?)?.toInt();
    final txCount = (todayStats?['count'] as num?)?.toInt();

    final dailySummary = todaySummaryAsync.when(
      data: (val) => val,
      loading: () => null,
      error: (_, _) => null,
    );
    final totalExpenses = dailySummary?.totalExpenses;
    final avgBasket = todayTotal != null && txCount != null && txCount > 0
        ? (todayTotal ~/ txCount)
        : null;

    final drawerSubtitle = switch (registerStatus.mode) {
      CashRegisterMode.open || CashRegisterMode.openByOther =>
        registerStatus.register?.name ?? 'Laci kasir aktif',
      _ => registerStatus.register?.name ?? 'Laci kasir',
    };

    return AppKpiStrip(
      items: [
        AppKpiItem(
          label: 'Penjualan Bersih Hari Ini',
          value: todayTotal == null ? '—' : formatCurrency(todayTotal),
          subtitle: txCount == null
              ? 'Data belum tersedia'
              : todayGross == null
              ? '$txCount pesanan selesai'
              : '$txCount pesanan · bruto ${formatCurrency(todayGross)}',
          footer: SalesVoidNote(stats: todayStats),
          icon: Icons.trending_up_rounded,
          iconBackgroundColor: AppColors.accentSurface,
          iconColor: AppColors.accent,
        ),
        AppKpiItem(
          label: 'Total Pengeluaran',
          value: totalExpenses == null ? '—' : formatCurrency(totalExpenses),
          subtitle: 'Belanja Bahan & Operasional',
          icon: Icons.receipt_long_rounded,
          iconBackgroundColor: AppColors.errorSurface,
          iconColor: AppColors.onErrorSurface,
        ),
        AppKpiItem(
          label: 'Kas di Laci (Cash Drawer)',
          value: expectedCash == null ? '—' : formatCurrency(expectedCash),
          valueColor: expectedCash == null ? null : AppColors.accent,
          subtitle: drawerSubtitle,
          icon: Icons.savings_outlined,
          iconBackgroundColor: AppColors.accentSurface,
          iconColor: AppColors.primary,
        ),
        AppKpiItem(
          label: 'Rata-rata Transaksi',
          value: avgBasket == null ? '—' : formatCurrency(avgBasket),
          subtitle: 'Penjualan bersih ÷ jumlah nota',
          icon: Icons.calculate_outlined,
          iconBackgroundColor: AppColors.infoSurface,
          iconColor: AppColors.onInfoSurface,
        ),
      ],
    );
  }
}
