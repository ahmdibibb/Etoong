import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';
import '../../../utils/date_format.dart';
import '../../../widgets/app_badge.dart';

/// Strip navigasi tanggal Rekap Kas.
class RekapKasDateNavBar extends StatelessWidget {
  const RekapKasDateNavBar({
    super.key,
    required this.selectedDate,
    required this.isToday,
    required this.isNextDisabled,
    required this.onPrevDay,
    required this.onNextDay,
    required this.onPickDate,
  });

  final DateTime selectedDate;
  final bool isToday;
  final bool isNextDisabled;
  final VoidCallback onPrevDay;
  final VoidCallback onNextDay;
  final VoidCallback onPickDate;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: AppColors.cardDecoration(radius: AppTheme.radiusLg),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.chevron_left_rounded, size: 24),
            onPressed: onPrevDay,
            tooltip: 'Hari Sebelumnya',
            color: AppColors.textPrimary,
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          ),
          Expanded(
            child: InkWell(
              onTap: onPickDate,
              borderRadius: BorderRadius.circular(AppTheme.radiusSm),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 6,
                    horizontal: 8,
                  ),
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      const Icon(
                        Icons.calendar_today_outlined,
                        size: 15,
                        color: AppColors.textSecondary,
                      ),
                      Text(
                        AppDateFormat.dateShortId.format(selectedDate),
                        style: (textTheme.titleSmall ??
                                const TextStyle(fontSize: 14))
                            .copyWith(
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            )
                            .tnum,
                      ),
                      AppBadge(
                        label: isToday ? 'Hari Ini' : 'Arsip',
                        tone: isToday
                            ? AppBadgeTone.success
                            : AppBadgeTone.warning,
                        icon: isToday
                            ? Icons.check_circle_outline
                            : Icons.lock_outline,
                        compact: true,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            icon: Icon(
              Icons.chevron_right_rounded,
              size: 24,
              color: isNextDisabled
                  ? AppColors.border
                  : AppColors.textPrimary,
            ),
            onPressed: isNextDisabled ? null : onNextDay,
            tooltip: 'Hari Berikutnya',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          ),
        ],
      ),
    );
  }
}
