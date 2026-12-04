import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';
import '../../../utils/date_format.dart';
import '../../../widgets/app_badge.dart';
import '../models/attendance_record.dart';
import '../models/employee.dart';

/// Kartu karyawan datar (`radius 12`) untuk absensi harian.
/// Nama karyawan dan badge status membungkus alami tanpa pemotongan elipsis,
/// dan tombol aksi `Absen Masuk` / `Absen Pulang` menjaga target sentuh >= 48 dp.
class EmployeeGridItem extends StatelessWidget {
  final Employee employee;
  final AttendanceRecord? todayRecord;
  final VoidCallback onTap;

  const EmployeeGridItem({
    super.key,
    required this.employee,
    this.todayRecord,
    required this.onTap,
  });

  Color _avatarColor(String name) {
    const colors = [
      AppColors.info,
      AppColors.success,
      AppColors.warning,
      AppColors.accent,
      AppColors.primarySoft,
      AppColors.primary,
    ];
    final hash = name.codeUnits.fold<int>(0, (sum, c) => sum + c);
    return colors[hash % colors.length];
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return name.substring(0, name.length >= 2 ? 2 : 1).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final color = _avatarColor(employee.name);
    final initials = _initials(employee.name);
    final isWorking = todayRecord != null && !todayRecord!.isCheckedOut;
    final textTheme = Theme.of(context).textTheme;

    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppTheme.radiusLg),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppTheme.radiusLg),
            border: Border.all(
              color: isWorking ? AppColors.success : AppColors.border,
              width: isWorking ? 1.5 : 1.0,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: color.withValues(alpha: 0.25),
                        width: 1.5,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      initials,
                      style: (textTheme.titleMedium ??
                              const TextStyle(fontSize: 15))
                          .copyWith(fontWeight: FontWeight.w700, color: color),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          employee.name,
                          style: (textTheme.titleMedium ??
                                  const TextStyle(fontSize: 15))
                              .copyWith(
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                        ),
                        const SizedBox(height: 6),
                        _buildStatusBadge(),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: _buildActionButton(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatusBadge() {
    if (todayRecord == null) {
      return const AppBadge(
        label: 'Belum absen hari ini',
        tone: AppBadgeTone.neutral,
        showDot: true,
        compact: true,
      );
    }

    if (todayRecord!.isCheckedOut) {
      final duration = todayRecord!.workDuration!;
      final hours = duration.inHours;
      final minutes = duration.inMinutes % 60;
      final durasiText = '${hours}j ${minutes}m';
      final inTime = AppDateFormat.timeHm.format(todayRecord!.clockIn);
      final outTime = AppDateFormat.timeHm.format(todayRecord!.clockOut!);

      return AppBadge(
        label: 'Pulang • $durasiText ($inTime-$outTime)',
        tone: AppBadgeTone.info,
        icon: Icons.check_circle_outline,
        compact: true,
      );
    }

    final jamMasuk = AppDateFormat.timeHm.format(todayRecord!.clockIn);
    return AppBadge(
      label: 'Sedang Bekerja • Masuk $jamMasuk WIB',
      tone: AppBadgeTone.success,
      showDot: true,
      compact: true,
    );
  }

  Widget _buildActionButton() {
    if (todayRecord == null) {
      return FilledButton.icon(
        onPressed: onTap,
        icon: const Icon(Icons.login_rounded, size: 16),
        label: const Text('Absen Masuk'),
      );
    }

    if (!todayRecord!.isCheckedOut) {
      return OutlinedButton.icon(
        onPressed: onTap,
        icon: const Icon(Icons.logout_rounded, size: 16),
        label: const Text('Absen Pulang'),
      );
    }

    return const AppBadge(
      label: 'Selesai',
      tone: AppBadgeTone.neutral,
      icon: Icons.done_all_rounded,
    );
  }
}
