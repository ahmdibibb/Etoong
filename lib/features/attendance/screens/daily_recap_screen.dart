import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/app_theme.dart';
import '../../../utils/app_error_message.dart';
import '../../../utils/date_format.dart';
import '../../../utils/date_range.dart';
import '../../../widgets/app_badge.dart';
import '../../../widgets/app_kpi_strip.dart';
import '../models/attendance_record.dart';
import '../models/employee.dart';
import '../providers/attendance_providers.dart';

class DailyRecapScreen extends ConsumerStatefulWidget {
  const DailyRecapScreen({super.key});

  @override
  ConsumerState<DailyRecapScreen> createState() => _DailyRecapScreenState();
}

class _DailyRecapScreenState extends ConsumerState<DailyRecapScreen> {
  Timer? _autoRefreshTimer;

  @override
  void initState() {
    super.initState();
    _autoRefreshTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _refresh(),
    );
  }

  @override
  void dispose() {
    _autoRefreshTimer?.cancel();
    super.dispose();
  }

  void _refresh() {
    if (!mounted) return;
    final date = ref.read(rekapDateProvider);
    final normalized = _normalize(date);
    ref.invalidate(dailyAttendanceProvider(normalized));
    ref.invalidate(activeEmployeesProvider);
  }

  DateTime _normalize(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  @override
  Widget build(BuildContext context) {
    final selectedDate = ref.watch(rekapDateProvider);
    final normalized = _normalize(selectedDate);
    final isToday = DateRange.isToday(selectedDate);
    final attendanceAsync = ref.watch(dailyAttendanceProvider(normalized));
    final employeesAsync = ref.watch(activeEmployeesProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Rekap Absensi'),
        actions: [
          if (!isToday)
            TextButton.icon(
              onPressed: () {
                ref.read(rekapDateProvider.notifier).goToToday();
              },
              icon: const Icon(Icons.today, size: 18),
              label: const Text('Hari Ini'),
            ),
        ],
      ),
      body: Column(
        children: [
          _buildDateNavBar(selectedDate, isToday),
          Expanded(
            child: employeesAsync.when(
              data: (employees) => attendanceAsync.when(
                data: (records) =>
                    _buildContent(employees, records, normalized),
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, _) => _buildError(err, normalized),
              ),
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => _buildError(err, normalized),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDateNavBar(DateTime selectedDate, bool isToday) {
    final isTomorrowOrFuture = selectedDate
        .add(const Duration(days: 1))
        .isAfter(DateRange.startOfNextDay(DateRange.nowJakarta()));
    final isNextDisabled = isTomorrowOrFuture || isToday;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          IconButton(
            style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
            icon: const Icon(Icons.chevron_left_rounded, size: 28),
            onPressed: () => ref.read(rekapDateProvider.notifier).previousDay(),
            tooltip: 'Hari sebelumnya',
          ),
          Expanded(
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.calendar_today,
                    size: 16,
                    color: AppColors.textSecondary,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      AppDateFormat.dayDateLongId.format(selectedDate),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ).tnum,
                    ),
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
            icon: Icon(
              Icons.chevron_right_rounded,
              size: 28,
              color: isNextDisabled ? AppColors.border : null,
            ),
            onPressed: isNextDisabled
                ? null
                : () => ref.read(rekapDateProvider.notifier).nextDay(),
            tooltip: 'Hari berikutnya',
          ),
        ],
      ),
    );
  }

  Widget _buildContent(
    List<Employee> employees,
    List<AttendanceRecord> records,
    DateTime normalized,
  ) {
    final recordMap = <String, AttendanceRecord>{};
    for (final record in records) {
      recordMap[record.employeeId] = record;
    }

    final hadir = records.length;
    final belumAbsen = employees.length - hadir;

    return RefreshIndicator(
      onRefresh: () async => _refresh(),
      child: ListView(
        padding: const EdgeInsets.all(AppTheme.spacingMd),
        children: [
          AppKpiStrip(
            useLargeValue: true,
            items: [
              AppKpiItem(
                label: 'Hadir',
                value: '$hadir',
                icon: Icons.check_circle_outline,
                iconBackgroundColor: AppColors.successSurface,
                iconColor: AppColors.onSuccessSurface,
                valueColor: AppColors.onSuccessSurface,
              ),
              AppKpiItem(
                label: 'Belum Absen',
                value: '$belumAbsen',
                icon: Icons.cancel_outlined,
                iconBackgroundColor: AppColors.surfaceMuted,
                iconColor: AppColors.textSecondary,
              ),
              AppKpiItem(
                label: 'Total',
                value: '${employees.length}',
                icon: Icons.people_outline,
                iconBackgroundColor: AppColors.accentSurface,
                iconColor: AppColors.primary,
              ),
            ],
          ),
          const SizedBox(height: 16),
          ...employees.map((employee) {
            final record = recordMap[employee.id];
            return Padding(
              padding: const EdgeInsets.only(bottom: AppTheme.spacingSm),
              child: _buildRecapItem(employee, record),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildRecapItem(Employee employee, AttendanceRecord? record) {
    final avatarColor = _getAvatarColor(employee.name);
    final initials = _getInitials(employee.name);

    final bool isHadir = record != null;
    final String jamMasuk = isHadir
        ? AppDateFormat.timeHm.format(record.clockIn)
        : '—';
    final String jamPulang = isHadir && record.isCheckedOut
        ? AppDateFormat.timeHm.format(record.clockOut!)
        : '—';

    String? durasiText;
    if (isHadir && record.isCheckedOut) {
      final d = record.workDuration!;
      durasiText = '${d.inHours}j ${d.inMinutes % 60}m';
    }

    final timeStyle = const TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w500,
      color: AppColors.textSecondary,
    ).tnum;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppTheme.spacingMd,
        vertical: 12,
      ),
      decoration: AppColors.cardDecoration(radius: AppTheme.radiusLg),
      child: Row(
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: avatarColor.withValues(alpha: 0.15),
            child: Text(
              initials,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: avatarColor,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  employee.name,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.login_rounded,
                          size: 14,
                          color: AppColors.textSecondary,
                        ),
                        const SizedBox(width: 4),
                        Text(jamMasuk, style: timeStyle),
                      ],
                    ),
                    const Text(
                      '—',
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.logout_rounded,
                          size: 14,
                          color: AppColors.textSecondary,
                        ),
                        const SizedBox(width: 4),
                        Text(jamPulang, style: timeStyle),
                      ],
                    ),
                    if (durasiText != null)
                      AppBadge(
                        label: durasiText,
                        tone: AppBadgeTone.info,
                        compact: true,
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          AppBadge(
            label: isHadir ? 'Hadir' : 'Belum',
            tone: isHadir ? AppBadgeTone.success : AppBadgeTone.neutral,
          ),
        ],
      ),
    );
  }

  Widget _buildError(Object error, DateTime normalized) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 48, color: AppColors.error),
            const SizedBox(height: 12),
            const Text(
              'Gagal memuat data rekap',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              userMessage(error),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () {
                ref.invalidate(dailyAttendanceProvider(normalized));
                ref.invalidate(activeEmployeesProvider);
              },
              icon: const Icon(Icons.refresh),
              label: const Text('Coba Lagi'),
            ),
          ],
        ),
      ),
    );
  }

  Color _getAvatarColor(String name) {
    const colors = [
      AppColors.accent,
      AppColors.success,
      AppColors.warning,
      AppColors.primary,
      AppColors.info,
      AppColors.primarySoft,
    ];
    final hash = name.codeUnits.fold<int>(0, (sum, c) => sum + c);
    return colors[hash % colors.length];
  }

  String _getInitials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return name.substring(0, name.length >= 2 ? 2 : 1).toUpperCase();
  }
}
