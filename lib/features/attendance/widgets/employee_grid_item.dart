import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/attendance_record.dart';
import '../models/employee.dart';
import '../../../utils/date_format.dart';

/// Item kartu karyawan modern untuk operasional absensi harian.
/// Menampilkan avatar inisial, status kerja real-time, dan tombol aksi langsung.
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
      Color(0xFF0284C7), // Sky
      Color(0xFF16A34A), // Emerald
      Color(0xFFD97706), // Amber
      Color(0xFF7C3AED), // Violet
      Color(0xFF0F766E), // Teal
      Color(0xFFEA580C), // Orange
      Color(0xFF4338CA), // Indigo
      Color(0xFF0891B2), // Cyan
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

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: todayRecord != null && !todayRecord!.isCheckedOut
                  ? const Color(0xFFBBF7D0) // Soft green highlight for actively working
                  : const Color(0xFFE2E8F0),
              width: todayRecord != null && !todayRecord!.isCheckedOut ? 1.5 : 1.0,
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x06000000),
                blurRadius: 8,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              // ─── Avatar Inisial ───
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
                  style: GoogleFonts.inter(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ),

              const SizedBox(width: 12),

              // ─── Nama & Status Kerja ───
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      employee.name,
                      style: GoogleFonts.inter(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF0F172A),
                        letterSpacing: -0.2,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    _buildStatusSubtitle(),
                  ],
                ),
              ),

              const SizedBox(width: 8),

              // ─── Direct Action Button ───
              // Boleh menyusut: pada text scale besar label tombol tidak
              // boleh mendorong nama karyawan keluar dari kartu.
              Flexible(child: _buildActionButton()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatusSubtitle() {
    // Sel grid di tablet bisa sempit; teks status tidak boleh menentukan
    // lebar kartu, jadi selalu dipotong dengan elipsis.
    final style = GoogleFonts.inter(
      fontSize: 12,
      fontWeight: FontWeight.w500,
      color: const Color(0xFF64748B),
    );

    if (todayRecord == null) {
      return _statusRow(
        dotColor: const Color(0xFF94A3B8),
        text: 'Belum absen hari ini',
        style: style,
      );
    }

    if (todayRecord!.isCheckedOut) {
      final duration = todayRecord!.workDuration!;
      final hours = duration.inHours;
      final minutes = duration.inMinutes % 60;
      final durasiText = '${hours}j ${minutes}m';
      final inTime = AppDateFormat.timeHm.format(todayRecord!.clockIn);
      final outTime = AppDateFormat.timeHm.format(todayRecord!.clockOut!);

      return _statusRow(
        icon: Icons.check_circle_outline,
        iconColor: const Color(0xFF0284C7),
        text: 'Pulang • $durasiText ($inTime-$outTime)',
        style: GoogleFonts.inter(
          fontSize: 11.5,
          fontWeight: FontWeight.w500,
          color: const Color(0xFF0284C7),
        ),
      );
    }

    // Aktif Bekerja (Sudah Masuk, belum pulang)
    final jamMasuk = AppDateFormat.timeHm.format(todayRecord!.clockIn);
    return _statusRow(
      dotColor: const Color(0xFF16A34A),
      text: 'Sedang Bekerja • Masuk $jamMasuk WIB',
      style: GoogleFonts.inter(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: const Color(0xFF16A34A),
      ),
    );
  }

  Widget _statusRow({
    Color? dotColor,
    IconData? icon,
    Color? iconColor,
    required String text,
    required TextStyle style,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (dotColor != null)
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
        if (icon != null) Icon(icon, size: 13, color: iconColor),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            text,
            style: style,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _buildActionButton() {
    if (todayRecord == null) {
      // Tombol Absen Masuk
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xFFF0FDF4),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFF86EFAC)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.login_rounded,
              size: 14,
              color: Color(0xFF15803D),
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                'Absen Masuk',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF15803D),
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (!todayRecord!.isCheckedOut) {
      // Tombol Absen Pulang
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xFFF0F9FF),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFF7DD3FC)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.logout_rounded,
              size: 14,
              color: Color(0xFF0369A1),
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                'Absen Pulang',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF0369A1),
                ),
              ),
            ),
          ],
        ),
      );
    }

    // Sudah selesai
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.done_all_rounded,
            size: 14,
            color: Color(0xFF64748B),
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              'Selesai',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF64748B),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
