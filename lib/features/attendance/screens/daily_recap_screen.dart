import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../config/luxury_theme.dart';
import '../../../config/app_theme.dart';
import '../../../utils/date_range.dart';
import '../models/employee.dart';
import '../models/attendance_record.dart';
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
    // Refresh otomatis setiap 30 detik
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
        title: const Text(
          'Rekap Absensi',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
        ),
        actions: [
          if (!isToday)
            TextButton.icon(
              onPressed: () {
                ref.read(rekapDateProvider.notifier).goToToday();
              },
              icon: const Icon(Icons.today, size: 18),
              label: const Text('Hari Ini'),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.goldBase,
                textStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          // ── Date Navigation Bar ──
          _buildDateNavBar(selectedDate, isToday),

          // ── Content ──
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

  // ══════════════════════════════════════════════
  // DATE NAVIGATION
  // ══════════════════════════════════════════════

  Widget _buildDateNavBar(DateTime selectedDate, bool isToday) {
    final isTomorrowOrFuture = selectedDate
        .add(const Duration(days: 1))
        .isAfter(
          DateTime(
            DateTime.now().year,
            DateTime.now().month,
            DateTime.now().day + 1,
          ),
        );
    final isNextDisabled = isTomorrowOrFuture || isToday;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: const Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          IconButton(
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
                  Text(
                    DateFormat(
                      'EEEE, dd MMMM yyyy',
                      'id_ID',
                    ).format(selectedDate),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          IconButton(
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

  // ══════════════════════════════════════════════
  // CONTENT
  // ══════════════════════════════════════════════

  Widget _buildContent(
    List<Employee> employees,
    List<AttendanceRecord> records,
    DateTime normalized,
  ) {
    // Map record berdasarkan employee_id untuk lookup cepat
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
          // ── Summary Bar ──
          _buildSummaryBar(hadir, belumAbsen, employees.length),

          const SizedBox(height: 16),

          // ── List Karyawan ──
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

  Widget _buildSummaryBar(int hadir, int belumAbsen, int total) {
    return Container(
      padding: const EdgeInsets.all(AppTheme.spacingMd),
      decoration: AppColors.cardDecoration(radius: AppTheme.radiusMd),
      child: Row(
        children: [
          Expanded(
            child: _summaryChip(
              icon: Icons.check_circle_outline,
              label: 'Hadir',
              count: hadir,
              color: AppColors.success,
              bgColor: AppColors.successDim,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _summaryChip(
              icon: Icons.cancel_outlined,
              label: 'Belum Absen',
              count: belumAbsen,
              color: AppColors.textMuted,
              bgColor: AppColors.surfaceLight,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _summaryChip(
              icon: Icons.people_outline,
              label: 'Total',
              count: total,
              color: AppColors.goldBase,
              bgColor: AppColors.goldBase.withValues(alpha: 0.08),
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryChip({
    required IconData icon,
    required String label,
    required int count,
    required Color color,
    required Color bgColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
      ),
      child: Column(
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(height: 4),
          Text(
            '$count',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecapItem(Employee employee, AttendanceRecord? record) {
    final avatarColor = _getAvatarColor(employee.name);
    final initials = _getInitials(employee.name);

    final bool isHadir = record != null;
    final String jamMasuk = isHadir
        ? DateFormat('HH:mm').format(record.clockIn)
        : '—';
    final String jamPulang = isHadir && record.isCheckedOut
        ? DateFormat('HH:mm').format(record.clockOut!)
        : '—';

    String? durasiText;
    if (isHadir && record.isCheckedOut) {
      final d = record.workDuration!;
      durasiText = '${d.inHours}j ${d.inMinutes % 60}m';
    }

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppTheme.spacingMd,
        vertical: 12,
      ),
      decoration: AppColors.cardDecoration(radius: AppTheme.radiusMd),
      child: Row(
        children: [
          // Avatar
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

          // Nama + jam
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
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    const Icon(
                      Icons.login_rounded,
                      size: 14,
                      color: AppColors.textMuted,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      jamMasuk,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: isHadir
                            ? AppColors.textSecondary
                            : AppColors.textMuted,
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      '—',
                      style: TextStyle(color: AppColors.textMuted),
                    ),
                    const SizedBox(width: 8),
                    const Icon(
                      Icons.logout_rounded,
                      size: 14,
                      color: AppColors.textMuted,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      jamPulang,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: isHadir && record.isCheckedOut
                            ? AppColors.textSecondary
                            : AppColors.textMuted,
                      ),
                    ),
                    if (durasiText != null) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.goldBase.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          durasiText,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.goldBase,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),

          // Badge status
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: isHadir ? AppColors.successDim : AppColors.surfaceLight,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              isHadir ? 'Hadir' : 'Belum',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: isHadir ? AppColors.success : AppColors.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ══════════════════════════════════════════════
  // ERROR STATE
  // ══════════════════════════════════════════════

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
              '$error',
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

  // ── Helpers ──

  Color _getAvatarColor(String name) {
    const colors = [
      Color(0xFF3B82F6),
      Color(0xFF22C55E),
      Color(0xFFF59E0B),
      Color(0xFFEF4444),
      Color(0xFF8B5CF6),
      Color(0xFFEC4899),
      Color(0xFF14B8A6),
      Color(0xFFF97316),
      Color(0xFF6366F1),
      Color(0xFF06B6D4),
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
