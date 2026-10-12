import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../../config/luxury_theme.dart';
import '../../../providers/report_provider.dart';
import 'custom_date_picker.dart';

class ReportDateFilter extends ConsumerWidget {
  const ReportDateFilter({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filter = ref.watch(reportFilterProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ─── Period Tabs ───
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              _periodTab(context, ref, 'Hari', ReportPeriod.daily, filter.period),
              _periodTab(context, ref, 'Mgg', ReportPeriod.weekly, filter.period),
              _periodTab(context, ref, 'Bln', ReportPeriod.monthly, filter.period),
              Expanded(
                flex: 0,
                child: GestureDetector(
                  onTap: () => _pickCustomDateRange(context, ref),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: filter.period == ReportPeriod.custom
                          ? AppColors.goldBase.withValues(alpha: 0.15)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.calendar_month_outlined,
                      size: 18,
                      color: filter.period == ReportPeriod.custom
                          ? AppColors.goldBase
                          : AppColors.textSecondary,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),

        // Period Subtitle
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 12, 0, 0),
          child: Text(
            _getPeriodSubtitle(filter),
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
              letterSpacing: 1,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }

  Widget _periodTab(BuildContext context, WidgetRef ref, String label, ReportPeriod period, ReportPeriod current) {
    final isSelected = period == current;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          if (period == ReportPeriod.monthly) {
            _pickMonth(context, ref);
          } else {
            ref.read(reportFilterProvider.notifier).update(
                ref.read(reportFilterProvider).copyWith(period: period, endDate: DateTime.now()));
          }
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? AppColors.goldBase.withValues(alpha: 0.15) : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                color: isSelected ? AppColors.goldBase : AppColors.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _getPeriodSubtitle(ReportFilterState filter) {
    final df = DateFormat('dd MMM yyyy');
    switch (filter.period) {
      case ReportPeriod.daily:
        return 'HARI INI, ${df.format(filter.endDate).toUpperCase()}';
      case ReportPeriod.weekly:
        final start = filter.endDate.subtract(const Duration(days: 6));
        return '${df.format(start).toUpperCase()} - ${df.format(filter.endDate).toUpperCase()}';
      case ReportPeriod.monthly:
        return DateFormat('MMMM yyyy').format(filter.endDate).toUpperCase();
      case ReportPeriod.custom:
        return '${df.format(filter.startDate).toUpperCase()} - ${df.format(filter.endDate).toUpperCase()}';
    }
  }

  Future<void> _pickMonth(BuildContext context, WidgetRef ref) async {
    final filter = ref.read(reportFilterProvider);
    final now = DateTime.now();

    final selectedMonth = await showDialog<DateTime>(
      context: context,
      builder: (ctx) {
        int selectedYear = filter.endDate.year;
        return StatefulBuilder(
          builder: (ctx, setDialogState) => AlertDialog(
            backgroundColor: AppColors.surface,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: AppColors.border)),
            title: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  icon: const Icon(Icons.chevron_left, color: AppColors.textPrimary),
                  onPressed: () {
                    setDialogState(() => selectedYear--);
                  },
                ),
                Text(
                  '$selectedYear',
                  style: GoogleFonts.playfairDisplay(fontSize: 18, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                ),
                IconButton(
                  icon: const Icon(Icons.chevron_right, color: AppColors.textPrimary),
                  onPressed: selectedYear < now.year
                      ? () {
                          setDialogState(() => selectedYear++);
                        }
                      : null,
                ),
              ],
            ),
            content: SizedBox(
              width: 300,
              height: 200,
              child: GridView.count(
                crossAxisCount: 3,
                childAspectRatio: 2,
                children: List.generate(12, (index) {
                  final month = index + 1;
                  final isDisabled = selectedYear == now.year && month > now.month;
                  final isCurrent = selectedYear == filter.endDate.year && month == filter.endDate.month && filter.period == ReportPeriod.monthly;
                  return GestureDetector(
                    onTap: isDisabled ? null : () {
                      Navigator.pop(ctx, DateTime(selectedYear, month, 15));
                    },
                    child: Container(
                      margin: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: isCurrent ? AppColors.goldBase.withValues(alpha: 0.2) : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isCurrent ? AppColors.goldBase : (isDisabled ? AppColors.borderLight : AppColors.border),
                        ),
                      ),
                      child: Center(
                        child: Text(
                          DateFormat('MMM').format(DateTime(2024, month)),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w500,
                            color: isDisabled ? AppColors.borderLight : (isCurrent ? AppColors.goldLight : AppColors.textPrimary),
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
          ),
        );
      },
    );

    if (selectedMonth != null) {
      ref.read(reportFilterProvider.notifier).update(
        filter.copyWith(
          period: ReportPeriod.monthly,
          endDate: selectedMonth,
        ),
      );
    }
  }

  Future<void> _pickCustomDateRange(BuildContext context, WidgetRef ref) async {
    final filter = ref.read(reportFilterProvider);
    final picked = await showDialog<DateTimeRange>(
      context: context,
      builder: (context) {
        return ModernDateRangePicker(
          initialStartDate: filter.startDate,
          initialEndDate: filter.endDate,
        );
      },
    );

    if (picked != null) {
      ref.read(reportFilterProvider.notifier).update(filter.copyWith(
            period: ReportPeriod.custom,
            startDate: picked.start,
            endDate: picked.end,
          ));
    }
  }
}
