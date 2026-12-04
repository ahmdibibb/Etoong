import 'package:flutter/material.dart';
import '../../../config/app_theme.dart';
import '../../../utils/date_format.dart';

class ModernDateRangePicker extends StatefulWidget {
  final DateTime initialStartDate;
  final DateTime initialEndDate;

  const ModernDateRangePicker({
    super.key,
    required this.initialStartDate,
    required this.initialEndDate,
  });

  @override
  State<ModernDateRangePicker> createState() => _ModernDateRangePickerState();
}

class _ModernDateRangePickerState extends State<ModernDateRangePicker> {
  late DateTime _currentMonth;
  DateTime? _startDate;
  DateTime? _endDate;

  @override
  void initState() {
    super.initState();
    _startDate = widget.initialStartDate;
    _endDate = widget.initialEndDate;
    // Set view to the month of the end date (typically current/latest)
    _currentMonth = DateTime(_endDate!.year, _endDate!.month);
  }

  void _nextMonth() {
    setState(() {
      _currentMonth = DateTime(_currentMonth.year, _currentMonth.month + 1);
    });
  }

  void _prevMonth() {
    setState(() {
      _currentMonth = DateTime(_currentMonth.year, _currentMonth.month - 1);
    });
  }

  void _onDayTapped(DateTime date) {
    setState(() {
      if (_startDate != null && _endDate != null) {
        // Reset selection
        _startDate = DateTime(date.year, date.month, date.day, 0, 0, 0);
        _endDate = null;
      } else if (_startDate != null && _endDate == null) {
        if (date.isBefore(_startDate!)) {
          _startDate = DateTime(date.year, date.month, date.day, 0, 0, 0);
        } else {
          // Set to 23:59:59 for end date
          _endDate = DateTime(date.year, date.month, date.day, 23, 59, 59);
          // Ensure start date is 00:00:00
          _startDate = DateTime(
            _startDate!.year,
            _startDate!.month,
            _startDate!.day,
            0,
            0,
            0,
          );
        }
      } else {
        _startDate = DateTime(date.year, date.month, date.day, 0, 0, 0);
      }
    });
  }

  bool _isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  bool _isDaySelected(DateTime date) {
    if (_startDate != null && _isSameDay(date, _startDate!)) return true;
    if (_endDate != null && _isSameDay(date, _endDate!)) return true;
    return false;
  }

  bool _isDayInRange(DateTime date) {
    if (_startDate != null && _endDate != null) {
      final d = DateTime(date.year, date.month, date.day);
      final s = DateTime(_startDate!.year, _startDate!.month, _startDate!.day);
      final e = DateTime(_endDate!.year, _endDate!.month, _endDate!.day);
      return d.isAfter(s) && d.isBefore(e);
    }
    return false;
  }

  Widget _buildHeader() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        _iconButton(Icons.chevron_left, _prevMonth),
        Text(
          AppDateFormat.monthYear.format(_currentMonth),
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
        _iconButton(Icons.chevron_right, _nextMonth),
      ],
    );
  }

  Widget _iconButton(IconData icon, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          border: Border.all(
            color: AppColors.borderLight.withValues(alpha: 0.5),
          ),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, size: 20, color: AppColors.textPrimary),
      ),
    );
  }

  Widget _buildWeekdays() {
    const days = ['Min', 'Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab'];
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: days
            .map(
              (e) => Expanded(
                child: Center(
                  child: Text(
                    e,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ),
            )
            .toList(),
      ),
    );
  }

  Widget _buildCalendarGrid() {
    final daysInMonth = DateTime(
      _currentMonth.year,
      _currentMonth.month + 1,
      0,
    ).day;
    final firstDayOfMonth = DateTime(
      _currentMonth.year,
      _currentMonth.month,
      1,
    );
    // 0 = Sunday, 1 = Monday ... 6 = Saturday
    int offset = firstDayOfMonth.weekday % 7;

    final prevMonthDays = DateTime(
      _currentMonth.year,
      _currentMonth.month,
      0,
    ).day;
    const totalCells = 42; // 6 rows of 7

    List<Widget> cells = [];
    for (int i = 0; i < totalCells; i++) {
      if (i < offset) {
        // Prev month day
        final dayNum = prevMonthDays - offset + i + 1;
        cells.add(_buildDayCell(dayNum, isCurrentMonth: false));
      } else if (i >= offset && i < daysInMonth + offset) {
        // Current month day
        final dayNum = i - offset + 1;
        final date = DateTime(_currentMonth.year, _currentMonth.month, dayNum);
        cells.add(_buildDayCell(dayNum, isCurrentMonth: true, date: date));
      } else {
        // Next month day
        final dayNum = i - (daysInMonth + offset) + 1;
        cells.add(_buildDayCell(dayNum, isCurrentMonth: false));
      }
    }

    return GridView.count(
      crossAxisCount: 7,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      childAspectRatio: 1.0,
      mainAxisSpacing: 4,
      crossAxisSpacing: 0,
      children: cells,
    );
  }

  Widget _buildDayCell(
    int day, {
    required bool isCurrentMonth,
    DateTime? date,
  }) {
    if (!isCurrentMonth || date == null) {
      return Center(
        child: Text(
          '$day',
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w400,
            color: AppColors.borderLight,
          ),
        ),
      );
    }

    final isSelected = _isDaySelected(date);
    final inRange = _isDayInRange(date);
    final isToday = _isSameDay(date, DateTime.now());

    // Background handling for range connecting lines
    Widget innerCell = Container(
      margin: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: isSelected ? AppColors.info : Colors.transparent,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Text(
        '$day',
        style: TextStyle(
          fontSize: 14,
          fontWeight: isSelected
              ? FontWeight.w600
              : (isToday ? FontWeight.bold : FontWeight.w500),
          color: isSelected
              ? Colors.white
              : (isToday ? AppColors.info : AppColors.textPrimary),
        ),
      ),
    );

    Widget clickableCell = GestureDetector(
      onTap: () => _onDayTapped(date),
      behavior: HitTestBehavior.opaque,
      child: innerCell,
    );

    if (inRange) {
      return Container(
        color: AppColors.infoSurface.withValues(alpha: 0.5),
        child: clickableCell,
      );
    }

    // Connective highlights for start/end dates
    if (isSelected && _startDate != null && _endDate != null) {
      if (_isSameDay(date, _startDate!) &&
          !_isSameDay(_startDate!, _endDate!)) {
        return Stack(
          children: [
            Positioned(
              right: 0,
              top: 0,
              bottom: 0,
              left: 24, // draw to right
              child: Container(color: AppColors.infoSurface.withValues(alpha: 0.5)),
            ),
            clickableCell,
          ],
        );
      }
      if (_isSameDay(date, _endDate!) && !_isSameDay(_startDate!, _endDate!)) {
        return Stack(
          children: [
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              right: 24, // draw to left
              child: Container(color: AppColors.infoSurface.withValues(alpha: 0.5)),
            ),
            clickableCell,
          ],
        );
      }
    }

    return clickableCell;
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20),
      child: Container(
        width: 360,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1A000000),
              blurRadius: 40,
              offset: Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildHeader(),
            _buildWeekdays(),
            _buildCalendarGrid(),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text(
                    'Batal',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () {
                    if (_startDate != null) {
                      Navigator.pop(
                        context,
                        DateTimeRange(
                          start: _startDate!,
                          end:
                              _endDate ??
                              DateTime(
                                _startDate!.year,
                                _startDate!.month,
                                _startDate!.day,
                                23,
                                59,
                                59,
                              ),
                        ),
                      );
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.info,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 12,
                    ),
                  ),
                  child: const Text(
                    'Simpan',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
