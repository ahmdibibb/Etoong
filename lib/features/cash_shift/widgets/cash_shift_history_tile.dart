import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';
import '../../../utils/currency_formatter.dart';
import '../../../utils/date_format.dart';
import '../models/cash_shift.dart';
import 'cash_shift_detail_sheet.dart';

class CashShiftHistoryTile extends StatelessWidget {
  const CashShiftHistoryTile({super.key, required this.shift});

  final CashShift shift;

  @override
  Widget build(BuildContext context) {
    final difference = shift.cashDifference;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          showDragHandle: true,
          builder: (_) => CashShiftDetailSheet(shift: shift),
        ),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      shift.shiftNumber,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      AppDateFormat.dateTimeShortId.format(shift.openedAt),
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        shift.isOpen
                            ? 'Berjalan'
                            : CurrencyFormatter.format(shift.closingCash ?? 0),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (!shift.isOpen && difference != null)
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                          difference == 0
                              ? 'Sesuai'
                              : 'Selisih ${CurrencyFormatter.format(difference)}',
                          style: TextStyle(
                            fontSize: 11,
                            color: difference == 0
                                ? AppColors.success
                                : AppColors.error,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right,
                size: 18,
                color: AppColors.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
