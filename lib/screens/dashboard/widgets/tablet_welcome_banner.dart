import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../config/app_theme.dart';
import '../../../config/permissions.dart';
import '../../../features/cash_shift/providers/cash_register_status_provider.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/rbac_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../../utils/date_format.dart';
import '../../../utils/date_range.dart';
import '../../../widgets/app_badge.dart';
import 'dashboard_cash_register_status.dart';

/// Top Welcome & Action Banner pada dashboard tablet.
/// Menampilkan sapaan, outlet aktif, waktu, serta aksi Rekap Kas & Buka Kasir POS.
class TabletWelcomeBanner extends ConsumerWidget {
  const TabletWelcomeBanner({super.key});

  String _getGreeting() {
    final hour = DateRange.nowJakarta().hour;
    if (hour < 11) return 'Selamat Pagi';
    if (hour < 15) return 'Selamat Siang';
    if (hour < 18) return 'Selamat Sore';
    return 'Selamat Malam';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(profileProvider);
    final storeName = ref.watch(
      settingsProvider.select(
        (s) => s.storeName.isEmpty ? 'Toko Utama' : s.storeName,
      ),
    );
    final status = ref.watch(cashRegisterStatusProvider);
    final canSell = canWidget(ref, Perm.posSell);

    final now = DateRange.nowJakarta();
    final formattedDate = AppDateFormat.dayDateLongNId.format(now);
    final timeStr = AppDateFormat.timeHm.format(now);
    final fullName = profileAsync.asData?.value?.fullName.trim() ?? '';
    final textTheme = Theme.of(context).textTheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      decoration: AppColors.cardDecoration(radius: AppTheme.radiusLg),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 640;

          final details = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  Text(
                    fullName.isEmpty
                        ? _getGreeting()
                        : '${_getGreeting()}, $fullName',
                    style: textTheme.headlineSmall,
                  ),
                  AppBadge(
                    label: storeName,
                    tone: AppBadgeTone.info,
                    compact: true,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 4,
                children: [
                  const Icon(
                    Icons.calendar_today_outlined,
                    size: 14,
                    color: AppColors.textSecondary,
                  ),
                  Text(
                    formattedDate,
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  Text(
                    '•',
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const Icon(
                    Icons.timer_outlined,
                    size: 14,
                    color: AppColors.textSecondary,
                  ),
                  Text(
                    'Tercatat $timeStr WIB',
                    style: textTheme.bodySmall
                        ?.copyWith(color: AppColors.textSecondary)
                        .tnum,
                  ),
                ],
              ),
            ],
          );

          final actions = Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              OutlinedButton.icon(
                onPressed: () => context.go('/rekap-kas'),
                icon: const Icon(Icons.lock_clock_outlined, size: 18),
                label: const Text('Rekap Kas'),
              ),
              if (status.mode == CashRegisterMode.openByOther)
                const DashboardCloseRegisterButton()
              else if (canSell)
                ElevatedButton.icon(
                  onPressed: () => context.go('/pos'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: AppColors.onPrimary,
                    elevation: 0,
                    minimumSize: const Size(48, 48),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 14,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                    ),
                  ),
                  icon: const Icon(Icons.point_of_sale_rounded, size: 18),
                  label: const Text('Buka Kasir POS'),
                ),
            ],
          );

          if (isNarrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [details, const SizedBox(height: 16), actions],
            );
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: details),
              const SizedBox(width: 16),
              Flexible(child: actions),
            ],
          );
        },
      ),
    );
  }
}
