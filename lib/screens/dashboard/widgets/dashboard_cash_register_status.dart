import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../config/app_theme.dart';
import '../../../config/permissions.dart';
import '../../../features/cash_shift/providers/cash_register_status_provider.dart';
import '../../../features/cash_shift/widgets/cash_register_actions.dart';
import '../../../providers/connectivity_provider.dart';
import '../../../providers/rbac_provider.dart';
import '../../../utils/date_format.dart';
import '../../../utils/date_range.dart';

String dashboardCashRegisterLabel(CashRegisterStatus status) {
  final shift = status.shift;
  return switch (status.mode) {
    CashRegisterMode.loading => 'Memuat status kasir…',
    CashRegisterMode.error => 'Status kasir tidak tersedia',
    CashRegisterMode.noPermission => 'Tidak ada akses kasir',
    CashRegisterMode.noActive => 'Belum ada laci aktif',
    CashRegisterMode.unselected => 'Laci belum dipilih',
    CashRegisterMode.closed => 'Kasir belum dibuka',
    CashRegisterMode.open when shift != null =>
      'Kasir terbuka · ${AppDateFormat.timeHm.format(DateRange.toJakarta(shift.openedAt))}',
    CashRegisterMode.open => 'Kasir terbuka',
    CashRegisterMode.openByOther =>
      'Laci dibuka ${status.openerName ?? 'kasir lain'}',
  };
}

class DashboardCashRegisterChip extends ConsumerWidget {
  const DashboardCashRegisterChip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(cashRegisterStatusProvider);
    final canSell = canWidget(ref, Perm.posSell);
    final linksToPos = canSell && status.mode != CashRegisterMode.openByOther;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppTheme.radiusFull),
      side: const BorderSide(color: AppColors.border),
    );
    return Material(
      color: AppColors.surfaceMuted,
      shape: shape,
      child: InkWell(
        customBorder: shape,
        onTap: linksToPos ? () => context.go('/pos') : null,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.point_of_sale_outlined,
                  size: 16,
                  color: AppColors.textSecondary,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    dashboardCashRegisterLabel(status),
                    style: (Theme.of(context).textTheme.labelSmall ??
                            const TextStyle(fontSize: 12))
                        .copyWith(
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        )
                        .tnum,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class DashboardCloseRegisterButton extends ConsumerWidget {
  const DashboardCloseRegisterButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(cashRegisterStatusProvider);
    if (status.mode != CashRegisterMode.openByOther ||
        status.shift == null ||
        !canWidget(ref, Perm.shiftClose)) {
      return const SizedBox.shrink();
    }
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        backgroundColor: AppColors.surface,
      ),
      onPressed: ref.watch(isOfflineProvider)
          ? null
          : () => showCloseCashier(context, status.shift!),
      child: const Text('Tutup Kasir'),
    );
  }
}
