import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../../config/app_theme.dart';
import '../../../providers/report_provider.dart';
import 'custom_date_picker.dart';

import '../../../utils/date_range.dart';

class ReportDateFilter extends ConsumerWidget {
  const ReportDateFilter({super.key});

  static const Color _navyPrimary = Color(0xFF0F172A);
  static const Color _border = Color(0xFFE2E8F0);
  static const Color _textPrimary = Color(0xFF0F172A);
  static const Color _textSecondary = Color(0xFF475569);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filter = ref.watch(reportFilterProvider);
    final canShiftForward = _canShiftForward(filter);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ─── Period Segmented Tabs ───
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _border),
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
                'Kustom',
                ReportPeriod.custom,
                filter.period,
                icon: Icons.calendar_month_outlined,
              ),
            ],
          ),
        ),

        const SizedBox(height: 10),

        // ─── Date Range Selector with Quick Shift Navigation ───
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _border),
            boxShadow: const [
              BoxShadow(
                color: Color(0x060F172A),
                blurRadius: 10,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              // Shift backward button
              IconButton(
                icon: const Icon(Icons.chevron_left_rounded, size: 22),
                color: _textPrimary,
                tooltip: 'Periode Sebelumnya',
                onPressed: () => _shiftDate(ref, filter, -1),
              ),

              // Date center info button (taps opens picker)
              Expanded(
                child: InkWell(
                  onTap: () => _handlePillTap(context, ref, filter),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 48),
                    padding: const EdgeInsets.symmetric(
                      vertical: 10,
                      horizontal: 4,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                _getDateRangeText(filter),
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.inter(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: _textPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(
                              Icons.keyboard_arrow_down_rounded,
                              size: 16,
                              color: _textSecondary,
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Rentang: ${_getDurationBadge(filter)}',
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: _textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // Shift forward button
              IconButton(
                icon: const Icon(Icons.chevron_right_rounded, size: 22),
                color: canShiftForward ? _textPrimary : const Color(0xFFCBD5E1),
                tooltip: 'Periode Berikutnya',
                onPressed: canShiftForward
                    ? () => _shiftDate(ref, filter, 1)
                    : null,
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _shiftDate(WidgetRef ref, ReportFilterState filter, int direction) {
    final now = DateRange.nowJakarta();
    switch (filter.period) {
      case ReportPeriod.daily:
        final nextDate = filter.endDate.add(Duration(days: direction));
        if (direction > 0 && nextDate.isAfter(now)) return;
        ref
            .read(reportFilterProvider.notifier)
            .update(filter.copyWith(endDate: nextDate, startDate: nextDate));
        break;
      case ReportPeriod.weekly:
        final nextDate = filter.endDate.add(Duration(days: direction * 7));
        if (direction > 0 && nextDate.isAfter(now)) return;
        ref
            .read(reportFilterProvider.notifier)
            .update(filter.copyWith(endDate: nextDate));
        break;
      case ReportPeriod.monthly:
        final currentMonth = filter.endDate;
        final nextMonth = DateTime(
          currentMonth.year,
          currentMonth.month + direction,
          1,
        );
        if (direction > 0 &&
            (nextMonth.year > now.year ||
                (nextMonth.year == now.year && nextMonth.month > now.month))) {
          return;
        }
        ref
            .read(reportFilterProvider.notifier)
            .update(filter.copyWith(endDate: nextMonth));
        break;
      case ReportPeriod.custom:
        break;
    }
  }

  bool _canShiftForward(ReportFilterState filter) {
    final now = DateRange.nowJakarta();
    switch (filter.period) {
      case ReportPeriod.daily:
        return filter.endDate.isBefore(DateRange.startOfDay(now));
      case ReportPeriod.weekly:
        return filter.endDate.isBefore(DateRange.startOfDay(now));
      case ReportPeriod.monthly:
        return filter.endDate.year < now.year ||
            (filter.endDate.year == now.year &&
                filter.endDate.month < now.month);
      case ReportPeriod.custom:
        return false;
    }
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
      child: Semantics(
        button: true,
        selected: isSelected,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () {
            if (period == ReportPeriod.custom) {
              _pickCustomDateRange(context, ref);
            } else {
              ref
                  .read(reportFilterProvider.notifier)
                  .update(
                    ref
                        .read(reportFilterProvider)
                        .copyWith(
                          period: period,
                          endDate: DateRange.nowJakarta(),
                        ),
                  );
            }
          },
          child: AnimatedContainer(
            constraints: const BoxConstraints(minHeight: 48),
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: isSelected ? _navyPrimary : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (icon != null) ...[
                        Icon(
                          icon,
                          size: 15,
                          color: isSelected ? Colors.white : _textSecondary,
                        ),
                        const SizedBox(width: 4),
                      ],
                      Text(
                        label ?? '',
                        maxLines: 1,
                        style: GoogleFonts.inter(
                          fontSize: 12.5,
                          fontWeight: isSelected
                              ? FontWeight.w600
                              : FontWeight.w500,
                          color: isSelected ? Colors.white : _textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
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
                  primary: AppColors.accent,
                  onPrimary: Colors.white,
                  onSurface: AppColors.ink,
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
              side: const BorderSide(color: AppColors.border),
            ),
            title: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  icon: const Icon(Icons.chevron_left, color: AppColors.ink),
                  onPressed: () {
                    setDialogState(() => selectedYear--);
                  },
                ),
                Text(
                  '$selectedYear',
                  style: GoogleFonts.inter(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.chevron_right, color: AppColors.ink),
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
                            ? AppColors.accentSurface
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isCurrent
                              ? AppColors.accent
                              : (isDisabled
                                    ? AppColors.borderLight
                                    : AppColors.border),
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
                                      ? AppColors.accent
                                      : AppColors.ink),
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
