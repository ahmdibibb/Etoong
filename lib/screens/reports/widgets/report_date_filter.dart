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
        // ─── Period Tabs (Segmented Tabs in Stitch Style) ───
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: AppColors.stitchVariant.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              _buildTab(
                context,
                ref,
                'Harian',
                ReportPeriod.daily,
                filter.period,
              ),
              _buildTab(
                context,
                ref,
                'Mingguan',
                ReportPeriod.weekly,
                filter.period,
              ),
              _buildTab(
                context,
                ref,
                'Bulanan',
                ReportPeriod.monthly,
                filter.period,
              ),
              _buildTab(
                context,
                ref,
                null,
                ReportPeriod.custom,
                filter.period,
                icon: Icons.calendar_month_outlined,
              ),
            ],
          ),
        ),

        const SizedBox(height: 10),

        // ─── Date Range Selector Pill ───
        GestureDetector(
          onTap: () => _handlePillTap(context, ref, filter),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: AppColors.cardDecoration(radius: 14),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: AppColors.stitchChipBg,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.calendar_today_rounded,
                        size: 16,
                        color: AppColors.stitchPrimary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Rentang Periode',
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: AppColors.stitchTextMuted,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _getDateRangeText(filter),
                          style: GoogleFonts.inter(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppColors.stitchTextDark,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.stitchContainerLow,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        _getDurationBadge(filter),
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.stitchPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 20,
                      color: AppColors.stitchTextMuted,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTab(
    BuildContext context,
    WidgetRef ref,
    String? label,
    ReportPeriod period,
    ReportPeriod current, {
    IconData? icon,
  }) {
    final isSelected = period == current;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          if (period == ReportPeriod.custom) {
            _pickCustomDateRange(context, ref);
          } else if (period == ReportPeriod.monthly) {
            ref
                .read(reportFilterProvider.notifier)
                .update(
                  ref
                      .read(reportFilterProvider)
                      .copyWith(period: period, endDate: DateTime.now()),
                );
          } else {
            ref
                .read(reportFilterProvider.notifier)
                .update(
                  ref
                      .read(reportFilterProvider)
                      .copyWith(period: period, endDate: DateTime.now()),
                );
          }
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: isSelected ? AppColors.stitchAccent : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: AppColors.stitchAccent.withValues(alpha: 0.3),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Center(
            child: icon != null
                ? Icon(
                    icon,
                    size: 18,
                    color: isSelected
                        ? Colors.white
                        : AppColors.stitchTextMuted,
                  )
                : Text(
                    label ?? '',
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: isSelected
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: isSelected
                          ? Colors.white
                          : AppColors.stitchTextMuted,
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  String _getDateRangeText(ReportFilterState filter) {
    final df = DateFormat('d MMM yyyy', 'id_ID');
    final dfShort = DateFormat('d MMM', 'id_ID');
    switch (filter.period) {
      case ReportPeriod.daily:
        return df.format(filter.endDate);
      case ReportPeriod.weekly:
        final start = filter.endDate.subtract(const Duration(days: 6));
        return '${dfShort.format(start)} - ${df.format(filter.endDate)}';
      case ReportPeriod.monthly:
        final start = DateTime(filter.endDate.year, filter.endDate.month, 1);
        final end = DateTime(filter.endDate.year, filter.endDate.month + 1, 0);
        return '${dfShort.format(start)} - ${df.format(end)}';
      case ReportPeriod.custom:
        return '${dfShort.format(filter.startDate)} - ${df.format(filter.endDate)}';
    }
  }

  String _getDurationBadge(ReportFilterState filter) {
    switch (filter.period) {
      case ReportPeriod.daily:
        return '1 Hari';
      case ReportPeriod.weekly:
        return '7 Hari';
      case ReportPeriod.monthly:
        final days = DateTime(
          filter.endDate.year,
          filter.endDate.month + 1,
          0,
        ).day;
        return '$days Hari';
      case ReportPeriod.custom:
        final days = filter.endDate.difference(filter.startDate).inDays + 1;
        return '$days Hari';
    }
  }

  Future<void> _handlePillTap(
    BuildContext context,
    WidgetRef ref,
    ReportFilterState filter,
  ) async {
    switch (filter.period) {
      case ReportPeriod.monthly:
        await _pickMonth(context, ref);
        break;
      case ReportPeriod.custom:
        await _pickCustomDateRange(context, ref);
        break;
      case ReportPeriod.daily:
      case ReportPeriod.weekly:
        final picked = await showDatePicker(
          context: context,
          initialDate: filter.endDate,
          firstDate: DateTime(2020),
          lastDate: DateTime.now(),
          builder: (context, child) {
            return Theme(
              data: Theme.of(context).copyWith(
                colorScheme: const ColorScheme.light(
                  primary: AppColors.stitchPrimary,
                  onPrimary: Colors.white,
                  onSurface: AppColors.stitchTextDark,
                ),
              ),
              child: child!,
            );
          },
        );
        if (picked != null) {
          ref
              .read(reportFilterProvider.notifier)
              .update(filter.copyWith(endDate: picked, startDate: picked));
        }
        break;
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
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: AppColors.stitchBorder),
            ),
            title: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  icon: const Icon(
                    Icons.chevron_left,
                    color: AppColors.stitchTextDark,
                  ),
                  onPressed: () {
                    setDialogState(() => selectedYear--);
                  },
                ),
                Text(
                  '$selectedYear',
                  style: GoogleFonts.inter(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppColors.stitchTextDark,
                  ),
                ),
                IconButton(
                  icon: const Icon(
                    Icons.chevron_right,
                    color: AppColors.stitchTextDark,
                  ),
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
                  final isDisabled =
                      selectedYear == now.year && month > now.month;
                  final isCurrent =
                      selectedYear == filter.endDate.year &&
                      month == filter.endDate.month &&
                      filter.period == ReportPeriod.monthly;
                  return GestureDetector(
                    onTap: isDisabled
                        ? null
                        : () {
                            Navigator.pop(
                              ctx,
                              DateTime(selectedYear, month, 15),
                            );
                          },
                    child: Container(
                      margin: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: isCurrent
                            ? AppColors.stitchChipBg
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isCurrent
                              ? AppColors.stitchPrimary
                              : (isDisabled
                                    ? AppColors.borderLight
                                    : AppColors.stitchBorder),
                        ),
                      ),
                      child: Center(
                        child: Text(
                          DateFormat(
                            'MMM',
                            'id_ID',
                          ).format(DateTime(2024, month)),
                          style: GoogleFonts.inter(
                            fontSize: 13,
                            fontWeight: isCurrent
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: isDisabled
                                ? AppColors.borderLight
                                : (isCurrent
                                      ? AppColors.stitchPrimary
                                      : AppColors.stitchTextDark),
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
      ref
          .read(reportFilterProvider.notifier)
          .update(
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
      ref
          .read(reportFilterProvider.notifier)
          .update(
            filter.copyWith(
              period: ReportPeriod.custom,
              startDate: picked.start,
              endDate: picked.end,
            ),
          );
    }
  }
}
