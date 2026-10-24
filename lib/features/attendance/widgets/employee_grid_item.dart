import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../config/luxury_theme.dart';
import '../../../config/app_theme.dart';
import '../models/employee.dart';
import '../models/attendance_record.dart';

/// Widget item karyawan untuk grid/list di halaman absensi.
/// Menampilkan avatar inisial, nama, dan status absensi hari ini.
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

  /// Warna avatar berdasarkan nama (konsisten per nama)
  Color _avatarColor(String name) {
    const colors = [
      Color(0xFF3B82F6), // Blue
      Color(0xFF22C55E), // Green
      Color(0xFFF59E0B), // Amber
      Color(0xFFEF4444), // Red
      Color(0xFF8B5CF6), // Purple
      Color(0xFFEC4899), // Pink
      Color(0xFF14B8A6), // Teal
      Color(0xFFF97316), // Orange
      Color(0xFF6366F1), // Indigo
      Color(0xFF06B6D4), // Cyan
    ];
    final hash = name.codeUnits.fold<int>(0, (sum, c) => sum + c);
    return colors[hash % colors.length];
  }

  /// Inisial dari nama karyawan (maks 2 huruf)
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

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTheme.spacingMd,
            vertical: AppTheme.spacingMd,
          ),
          decoration: AppColors.cardDecoration(radius: AppTheme.radiusMd),
          child: Row(
            children: [
              // ─── Avatar Inisial ───
              CircleAvatar(
                radius: 22,
                backgroundColor: color.withValues(alpha: 0.15),
                child: Text(
                  initials,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ),

              const SizedBox(width: 12),

              // ─── Nama + Status ───
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      employee.name,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    _buildStatusBadge(),
                  ],
                ),
              ),

              // ─── Chevron ───
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.textMuted,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatusBadge() {
    if (todayRecord == null) {
      // Belum absen
      return _badge(
        label: 'Belum Absen',
        color: AppColors.textMuted,
        bgColor: AppColors.surfaceLight,
      );
    }

    if (todayRecord!.isCheckedOut) {
      // Sudah pulang
      final duration = todayRecord!.workDuration!;
      final hours = duration.inHours;
      final minutes = duration.inMinutes % 60;
      final durasiText = '${hours}j ${minutes}m';

      return _badge(
        label: 'Sudah Pulang • $durasiText',
        color: AppColors.info,
        bgColor: AppColors.infoDim,
      );
    }

    // Sudah masuk, belum pulang
    final jamMasuk = DateFormat('HH:mm').format(todayRecord!.clockIn);
    return _badge(
      label: 'Sudah Masuk • $jamMasuk',
      color: AppColors.success,
      bgColor: AppColors.successDim,
    );
  }

  Widget _badge({
    required String label,
    required Color color,
    required Color bgColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}
