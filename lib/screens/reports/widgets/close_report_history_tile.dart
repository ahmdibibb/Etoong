import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';
import '../../../features/cash_shift/models/cash_shift_report.dart';
import '../../../utils/currency_formatter.dart';
import '../../../utils/date_format.dart';
import '../../../utils/date_range.dart';

class CloseReportHistoryTile extends StatelessWidget {
  const CloseReportHistoryTile({
    super.key,
    required this.shift,
    required this.showOutlet,
    required this.onTap,
  });

  final CashShiftReport shift;
  final bool showOutlet;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final difference = shift.cashDifference;
    final closingCash = shift.closingCash;
    final closedAt = shift.closedAt;
    final issue = switch (difference) {
      null => null,
      0 => 'Sesuai',
      final int amount =>
        '${amount < 0 ? 'Kurang' : 'Lebih'} ${formatCurrency(amount.abs())}',
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: AppColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (showOutlet)
                        Text(
                          shift.storeName,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      Text(
                        'Dibuka ${shift.openedByName ?? 'Pengguna'} · ${_wib(shift.openedAt)}',
                      ),
                      if (shift.isOpen)
                        Text(
                          shift.isStale
                              ? 'Masih terbuka · Kasir kemarin'
                              : 'Masih terbuka',
                        )
                      else
                        Text(
                          'Ditutup ${shift.closedByName ?? 'Pengguna'}'
                          '${closedAt == null ? '' : ' · ${_wib(closedAt)}'}',
                        ),
                      if (!shift.isOpen)
                        Text(
                          closingCash == null
                              ? 'Kas akhir belum tersedia'
                              : 'Kas akhir ${formatCurrency(closingCash)}',
                        ),
                      if (issue != null)
                        Text(
                          issue,
                          style: TextStyle(
                            color: difference == 0
                                ? AppColors.textPrimary
                                : AppColors.onErrorSurface,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      Text(
                        'Laci ${shift.registerCode}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(Icons.chevron_right, color: AppColors.textSecondary),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _wib(DateTime time) =>
      '${AppDateFormat.dateTimeShortId.format(DateRange.toJakarta(time))} WIB';
}
